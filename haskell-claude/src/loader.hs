-- The file is named `loader.hs` as the task requires; the module is `Loader`.
-- | Reading and validating @states.json@.
--
-- GHC ships no JSON library, so this module includes a small JSON parser built
-- on Parsec, which does come with the compiler.
module Loader
  ( Code
  , Borders
  , Json (..)
  , parseJson
  , parseBorders
  , loadBorders
  , restrict
  ) where

import Control.Monad (forM_, unless, when)
import Data.Char (chr, isAsciiLower, isAsciiUpper, isHexDigit)
import qualified Data.Map.Strict as Map
import qualified Data.Set as Set
import Numeric (readHex)
import System.IO (IOMode (ReadMode), hGetContents', hSetEncoding, utf8, withFile)
import Text.Parsec
import Text.Parsec.String (Parser)

-- | A region code such as @"wdc"@.
type Code = String

-- | Each region with the regions it borders. A value produced by this module
-- is always symmetric, free of self-borders and closed (every neighbour is
-- itself a key).
type Borders = Map.Map Code [Code]

data Json
  = JObject [(String, Json)]
  | JArray [Json]
  | JString String
  | JNumber Double
  | JBool Bool
  | JNull
  deriving (Eq, Show)

parseJson :: String -> Either String Json
parseJson = either (Left . show) Right . parse (spaces_ *> value <* eof) "JSON"

spaces_ :: Parser ()
spaces_ = skipMany (oneOf " \t\r\n")

lexeme :: Parser a -> Parser a
lexeme p = p <* spaces_

symbol :: Char -> Parser ()
symbol c = () <$ lexeme (char c)

value :: Parser Json
value =
  choice
    [ JObject <$> between (symbol '{') (symbol '}') (member `sepBy` symbol ',')
    , JArray <$> between (symbol '[') (symbol ']') (value `sepBy` symbol ',')
    , JString <$> lexeme stringLit
    , JNumber <$> lexeme number
    , JBool True <$ lexeme (string "true")
    , JBool False <$ lexeme (string "false")
    , JNull <$ lexeme (string "null")
    ]
  where
    member = (,) <$> lexeme stringLit <* symbol ':' <*> value

stringLit :: Parser String
stringLit = between (char '"') (char '"') (many character)
  where
    character = (char '\\' *> escape) <|> satisfy plain
    plain c = c /= '"' && c /= '\\' && c >= ' '
    escape =
      choice
        [ oneOf "\"\\/"
        , '\b' <$ char 'b'
        , '\f' <$ char 'f'
        , '\n' <$ char 'n'
        , '\r' <$ char 'r'
        , '\t' <$ char 't'
        , char 'u' *> unicode
        ]
    unicode = do
      high <- hex4
      if high >= 0xD800 && high < 0xDC00
        then do
          low <- string "\\u" *> hex4
          unless (low >= 0xDC00 && low < 0xE000) (fail "unpaired surrogate")
          pure (chr (0x10000 + (high - 0xD800) * 0x400 + (low - 0xDC00)))
        else pure (chr high)
    hex4 = do
      digits <- count 4 (satisfy isHexDigit)
      pure (sum (map fst (readHex digits)))

number :: Parser Double
number = do
  sign <- option "" (string "-")
  whole <- string "0" <|> many1 digit
  frac <- option "" ((:) <$> char '.' <*> many1 digit)
  ex <- option "" $ do
    e <- oneOf "eE"
    s <- option "" ((: []) <$> oneOf "+-")
    (e :) . (s ++) <$> many1 digit
  pure (read (sign ++ whole ++ frac ++ ex))

-- | Parse and validate the contents of a states file.
parseBorders :: String -> Either String Borders
parseBorders text = do
  document <- parseJson text
  top <- object "the document" document
  states <- field "the document" "states" top >>= object "\"states\""
  noDuplicates "region" (map fst states)
  borders <- Map.fromList <$> mapM region states
  when (Map.null borders) (Left "\"states\" is empty")
  checkBorders borders
  pure borders
  where
    region (code, json) = do
      unless (validCode code) $
        Left ("region code " ++ show code ++ " is not two or three letters")
      let here = "region " ++ show code
      fields <- object here json
      name <- field here "name" fields
      case name of
        JString _ -> pure ()
        _ -> Left (here ++ ": \"name\" must be a string")
      list <- field here "borders" fields
      neighbours <- case list of
        JArray items -> mapM (neighbour here) items
        _ -> Left (here ++ ": \"borders\" must be an array")
      noDuplicates (here ++ " neighbour") neighbours
      pure (code, neighbours)
    neighbour _ (JString s) = Right s
    neighbour here _ = Left (here ++ ": every border must be a string")
    validCode c =
      length c `elem` [2, 3] && all (\x -> isAsciiLower x || isAsciiUpper x) c

object :: String -> Json -> Either String [(String, Json)]
object _ (JObject fields) = Right fields
object what _ = Left (what ++ " must be an object")

field :: String -> String -> [(String, Json)] -> Either String Json
field what key fields = case [v | (k, v) <- fields, k == key] of
  [v] -> Right v
  [] -> Left (what ++ " has no \"" ++ key ++ "\"")
  _ -> Left (what ++ " has more than one \"" ++ key ++ "\"")

noDuplicates :: String -> [String] -> Either String ()
noDuplicates what = go Set.empty
  where
    go _ [] = Right ()
    go seen (x : xs)
      | Set.member x seen = Left ("duplicate " ++ what ++ " " ++ show x)
      | otherwise = go (Set.insert x seen) xs

checkBorders :: Borders -> Either String ()
checkBorders borders =
  forM_ (Map.toList borders) $ \(a, neighbours) ->
    forM_ neighbours $ \b -> do
      when (a == b) $ Left (show a ++ " borders itself")
      case Map.lookup b borders of
        Nothing -> Left (show a ++ " borders unknown region " ++ show b)
        Just back ->
          unless (a `elem` back) $
            Left (show a ++ " borders " ++ show b ++ " but not the reverse")

-- | Read a UTF-8 states file. I/O failures are raised as 'IOError'.
loadBorders :: FilePath -> IO (Either String Borders)
loadBorders path = withFile path ReadMode $ \handle -> do
  hSetEncoding handle utf8
  parseBorders <$> hGetContents' handle

-- | Keep only the listed regions and the borders between them.
restrict :: [Code] -> Borders -> Either String Borders
restrict wanted borders = do
  forM_ wanted $ \c ->
    unless (Map.member c borders) $ Left ("unknown region " ++ show c)
  let keep = Set.fromList wanted
  pure $
    Map.map (filter (`Set.member` keep)) (Map.restrictKeys borders keep)
