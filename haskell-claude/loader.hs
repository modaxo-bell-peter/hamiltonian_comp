-- | Reads and validates the map file.  Knows nothing about route finding.
module Loader
  ( Region (..)
  , RegionMap
  , parseMap
  , loadMap
  , restrict
  ) where

import Control.Exception (IOException, try)
import Control.Monad (forM, forM_, unless, when)
import Data.Char (chr, isControl, isHexDigit, ord)
import Data.List (sort)
import qualified Data.Map.Strict as Map
import qualified Data.Set as Set
import System.IO
import Text.Parsec hiding (try)
import Text.Parsec.String (Parser)

data Region = Region
  { regionName    :: String
  , regionBorders :: [String]
  } deriving (Eq, Show)

-- | Regions by code.  Borders are mutual and only mention codes in the map.
type RegionMap = Map.Map String Region

data Json
  = JObject [(String, Json)]
  | JArray [Json]
  | JString String
  | JOther            -- numbers, booleans and null: valid JSON, never needed

ws :: Parser ()
ws = skipMany (oneOf " \t\r\n")

token' :: Char -> Parser ()
token' c = char c >> ws

value :: Parser Json
value = choice
  [ JObject <$> between (token' '{') (token' '}') (member `sepBy` token' ',')
  , JArray <$> between (token' '[') (token' ']') (value `sepBy` token' ',')
  , JString <$> str
  , JOther <$ (literal <* ws)
  ] <?> "JSON value"
  where
    member = (,) <$> str <* token' ':' <*> value
    literal = string "true" <|> string "false" <|> string "null" <|> number
    number = do
      sign <- option "" (string "-")
      int <- string "0" <|> many1 digit
      frac <- option "" ((:) <$> char '.' <*> many1 digit)
      expo <- option "" $ do
        e <- oneOf "eE"
        s <- option "" ((: []) <$> oneOf "+-")
        ((e : s) ++) <$> many1 digit
      return (sign ++ int ++ frac ++ expo)

str :: Parser String
str = char '"' *> many character <* char '"' <* ws
  where
    character = (char '\\' *> escape)
            <|> satisfy (\c -> c /= '"' && c /= '\\' && not (isControl c && ord c < 32))
    escape = choice
      [ char '"', char '\\', char '/'
      , '\b' <$ char 'b', '\f' <$ char 'f', '\n' <$ char 'n'
      , '\r' <$ char 'r', '\t' <$ char 't'
      , char 'u' *> unicode
      ]
    hex4 = do
      ds <- count 4 (satisfy isHexDigit)
      return (read ("0x" ++ ds) :: Int)
    unicode = do
      hi <- hex4
      if hi >= 0xD800 && hi < 0xDC00
        then do
          lo <- string "\\u" *> hex4
          unless (lo >= 0xDC00 && lo < 0xE000) $ fail "unpaired surrogate"
          return (chr (0x10000 + (hi - 0xD800) * 0x400 + (lo - 0xDC00)))
        else return (chr hi)

-- | Parse and validate the text of a map file.
parseMap :: String -> Either String RegionMap
parseMap text = do
  json <- either (Left . ("invalid JSON: " ++) . show) Right
            (parse (ws *> value <* eof) "map" text)
  top <- object "the top level" json
  states <- field "the top level" "states" top >>= object "\"states\""
  regions <- forM (Map.toList states) $ \(code, entry) -> do
    let at = "region \"" ++ code ++ "\""
    when (null code) $ Left "a region code is empty"
    fields <- object at entry
    name <- field at "name" fields >>= asString (at ++ " name")
    borders <- field at "borders" fields >>= array (at ++ " borders")
                 >>= mapM (asString (at ++ " border"))
    return (code, Region name borders)
  let result = Map.fromList regions
  forM_ regions $ \(code, Region _ borders) -> do
    unless (Set.size (Set.fromList borders) == length borders) $
      Left ("region \"" ++ code ++ "\" lists a border twice")
    forM_ borders $ \other -> do
      when (other == code) $ Left ("region \"" ++ code ++ "\" borders itself")
      case Map.lookup other result of
        Nothing -> Left ("region \"" ++ code ++ "\" borders unknown region \"" ++ other ++ "\"")
        Just r -> unless (code `elem` regionBorders r) $
          Left ("border " ++ code ++ " - " ++ other ++ " is not mutual")
  return result
  where
    object _ (JObject kvs) = do
      let keys = sort (map fst kvs)
      forM_ (zip keys (drop 1 keys)) $ \(a, b) ->
        when (a == b) $ Left ("duplicate key \"" ++ a ++ "\"")
      return (Map.fromList kvs)
    object what _ = Left (what ++ " must be an object")
    array _ (JArray xs) = Right xs
    array what _ = Left (what ++ " must be an array")
    asString _ (JString s) = Right s
    asString what _ = Left (what ++ " must be a string")
    field what key = maybe (Left (what ++ " has no \"" ++ key ++ "\"")) Right . Map.lookup key

-- | Read a UTF-8 map file.
loadMap :: FilePath -> IO (Either String RegionMap)
loadMap path = do
  contents <- try $ withFile path ReadMode $ \h -> do
    hSetEncoding h utf8
    s <- hGetContents h
    length s `seq` return s
  return $ case contents of
    Left e -> Left ("cannot read map: " ++ show (e :: IOException))
    Right s -> parseMap s

-- | Keep only the listed regions and the borders among them.
restrict :: [String] -> RegionMap -> Either String RegionMap
restrict codes regions = do
  forM_ codes $ \c ->
    unless (Map.member c regions) $ Left ("unknown region \"" ++ c ++ "\"")
  let keep = Set.fromList codes
      trim r = r { regionBorders = filter (`Set.member` keep) (regionBorders r) }
  return (Map.map trim (Map.restrictKeys regions keep))
