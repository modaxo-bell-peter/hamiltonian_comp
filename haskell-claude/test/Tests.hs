-- | Tests, using only what ships with GHC. Run them with @./test.sh@.
module Main (main) where

import Cli
import Control.Exception (evaluate)
import Control.Monad (forM, forM_, unless)
import Data.Bits (shiftR, testBit)
import Data.IORef
import Data.List (isInfixOf, isPrefixOf, nub, sort, subsequences)
import qualified Data.Map.Strict as Map
import Data.Maybe (isJust, isNothing)
import Finder
import Loader
import System.Directory (copyFile, createDirectoryIfMissing)
import System.Exit (ExitCode (..), exitFailure)
import System.Process (readProcessWithExitCode)
import System.Timeout (timeout)

main :: IO ()
main = do
  failures <- newIORef (0 :: Int)
  let check name ok = unless ok $ do
        putStrLn ("FAIL: " ++ name)
        modifyIORef' failures (+ 1)
  usa <- either fail pure =<< loadBorders "states.json"
  finderTests check
  mapTests check usa
  loaderTests check
  cliTests check usa
  n <- readIORef failures
  if n == 0 then putStrLn "All tests passed" else exitFailure

type Check = String -> Bool -> IO ()

-- | Is this a route from @start@ visiting every region exactly once?
valid :: Borders -> Code -> [Code] -> Bool
valid borders start route =
  take 1 route == [start]
    && sort route == Map.keys borders
    && and (zipWith (\a b -> b `elem` borders Map.! a) route (drop 1 route))

graph :: [Code] -> [(Code, Code)] -> Borders
graph codes edges =
  Map.fromList
    [(c, nub ([b | (a, b) <- edges, a == c] ++ [a | (a, b) <- edges, b == c])) | c <- codes]

-- | Codes @aa@, @ab@, ... for test graphs.
names :: [Code]
names = [[a, b] | a <- ['a' .. 'z'], b <- ['a' .. 'z']]

-- | The obvious exponential search, as an independent referee.
bruteForce :: Borders -> Code -> Bool
bruteForce borders start = go start (filter (/= start) (Map.keys borders))
  where
    go _ [] = True
    go here left = or [go n (filter (/= n) left) | n <- borders Map.! here, n `elem` left]

finderTests :: Check -> IO ()
finderTests check = do
  let line = graph ["aa", "ab", "ac"] [("aa", "ab"), ("ab", "ac")]
  check "single region" (findRoute (graph ["aa"] []) "aa" == Just ["aa"])
  check "path" (findRoute line "aa" == Just ["aa", "ab", "ac"])
  check "start in the middle of a path" (isNothing (findRoute line "ab"))
  check "unknown start" (isNothing (findRoute line "zz"))
  check "disconnected" (isNothing (findRoute (graph ["aa", "ab"] []) "aa"))
  let star = graph ["aa", "ab", "ac", "ad"] [("aa", "ab"), ("aa", "ac"), ("aa", "ad")]
  check "two dead ends" (all (isNothing . findRoute star) (Map.keys star))

  -- Every graph on five vertices, then pseudo-random graphs on eight.
  let five = take 5 names
      pairs cs = [(a, b) | a <- cs, b <- cs, a < b]
      small = [graph five edges | edges <- subsequences (pairs five)]
      eight = take 8 names
      random seed =
        graph eight
          [p | (p, x) <- zip (pairs eight) (drop 1 (iterate lcg seed)), testBit (x `shiftR` 16) 0]
      lcg x = (x * 1103515245 + 12345) `mod` 2147483648 :: Int
      agrees g s =
        let found = findRoute g s
         in isJust found == bruteForce g s
              && maybe True (valid g s) found
              && findRouteWide g s == found
  forM_ (zip [0 :: Int ..] (small ++ map random [1 .. 1500])) $ \(i, g) ->
    check ("agrees with brute force, graph " ++ show i) (all (agrees g) (Map.keys g))

  -- More than 64 regions needs the wide sets.
  let long = take 100 names
      chain = graph long (zip long (drop 1 long))
  check "100 regions" (findRoute chain "aa" == Just long)
  check "100 regions, no route" (isNothing (findRoute chain "ab"))

mapTests :: Check -> Borders -> IO ()
mapTests check usa = do
  check "49 regions" (Map.size usa == 49)
  check "route from wdc" (maybe False (valid usa "wdc") (findRoute usa "wdc"))
  -- Every start either yields a valid route or none, within a time limit.
  forM_ (Map.keys usa) $ \s -> do
    done <- timeout 20000000 (evaluate (maybe True (valid usa s) (findRoute usa s)))
    check ("start " ++ s) (done == Just True)
  -- Maine hangs off New Hampshire, so a route from there must end there or
  -- leave at once; New York cuts New England off from everything else.
  check "no route from ny" (isNothing (findRoute usa "ny"))
  let west = ["wa", "or", "ca", "nv", "id"]
  forM_ [(west, "wa"), (["wdc", "md", "va"], "md"), (["me", "nh", "vt"], "me")] $ \(rs, s) ->
    check ("subset " ++ unwords rs) $ case restrict rs usa of
      Right part -> maybe False (valid part s) (findRoute part s)
      Left _ -> False
  check "subset without a route" $
    (flip findRoute "wa" <$> restrict ["wa", "ca"] usa) == Right Nothing
  check "unknown region in subset" (either (isInfixOf "zz") (const False) (restrict ["zz"] usa))

loaderTests :: Check -> IO ()
loaderTests check = do
  let region code bs = show code ++ ":{\"name\":\"n\",\"borders\":" ++ bs ++ "}"
      doc rs = "{\"states\":{" ++ concatMap id (commas rs) ++ "}}"
      commas = zipWith (++) ("" : repeat ",")
      pair = doc [region "aa" "[\"bb\"]", region "bb" "[\"aa\"]"]
      rejects why text expected =
        check ("rejects " ++ why) (either (isInfixOf expected) (const False) (parseBorders text))
  check "accepts a small map" $
    parseBorders pair == Right (graph ["aa", "bb"] [("aa", "bb")])
  check "JSON values and escapes" $
    parseJson " [1.5e1, -2, true, false, null, \"a\\n\\u00e9\\ud83d\\ude00\", {}] "
      == Right (JArray [JNumber 15, JNumber (-2), JBool True, JBool False, JNull, JString "a\n\233\128512", JObject []])
  forM_ ["", "{", "[1,]", "01", "\"\\x\"", "{} x"] $ \bad ->
    check ("bad JSON " ++ show bad) (either (const True) (const False) (parseJson bad))
  rejects "a non-object" "[]" "must be an object"
  rejects "missing states" "{}" "no \"states\""
  rejects "no regions" (doc []) "empty"
  rejects "a bad code" (doc [region "a" "[]"]) "two or three letters"
  rejects "a duplicate region" (doc [region "aa" "[]", region "aa" "[]"]) "duplicate region"
  rejects "a missing name" "{\"states\":{\"aa\":{\"borders\":[]}}}" "no \"name\""
  rejects "a non-string name" "{\"states\":{\"aa\":{\"name\":1,\"borders\":[]}}}" "must be a string"
  rejects "borders not an array" (doc [region "aa" "1"]) "must be an array"
  rejects "a numeric border" (doc [region "aa" "[1]"]) "must be a string"
  rejects "a duplicate border" (doc [region "aa" "[\"bb\",\"bb\"]", region "bb" "[\"aa\"]"]) "duplicate"
  rejects "a self border" (doc [region "aa" "[\"aa\"]"]) "itself"
  rejects "an unknown neighbour" (doc [region "aa" "[\"zz\"]"]) "unknown region"
  rejects "a one-way border" (doc [region "aa" "[\"bb\"]", region "bb" "[]"]) "not the reverse"

-- | Run the built program. @./test.sh@ builds it first.
cliTests :: Check -> Borders -> IO ()
cliTests check usa = do
  check "default options" (parseArgs [] == Right (Options "wdc" Nothing Nothing))
  check "all options" $
    parseArgs ["--start", "aa", "--regions", "aa,bb", "--data", "f"]
      == Right (Options "aa" (Just ["aa", "bb"]) (Just "f"))
  check "positional start" (fmap optStart (parseArgs ["md"]) == Right "md")
  check "median" (median [3, 1, 2] == 2 && median [4, 1, 3, 2] == 2.5)
  check "median format" (formatMedian 12.344 == "Median time: 12.34 ms")

  let run exe args = readProcessWithExitCode exe args ""
      timeLine l = "Median time: " `isPrefixOf` l && " ms" `isInfixOf` l
      output args = do
        (code, out, _) <- run "build/tour" args
        pure (code, lines out)
      split s = words (map (\c -> if c `elem` "->" then ' ' else c) s)
  results <- forM [[], ["--start", "wdc"]] output
  forM_ results $ \(code, out) -> check "default run" $ case out of
    [route, time] -> code == ExitSuccess && valid usa "wdc" (split route) && timeLine time
    _ -> False
  (code, out) <- output ["ny"]
  check "no route output" $
    code == ExitSuccess && take 1 out == ["No route exists"] && any timeLine (drop 1 out)
  forM_ [["zz"], ["--regions", "md,va"], ["--data", "missing"], ["--bogus"]] $ \args -> do
    (c, o) <- output args
    check ("error for " ++ unwords args) (c /= ExitSuccess && null o)

  -- The data really is read at run time: a copy of the program next to a
  -- different states.json answers for that map.
  createDirectoryIfMissing True "build/elsewhere/build"
  copyFile "build/tour" "build/elsewhere/build/tour"
  writeFile "build/elsewhere/states.json" $
    "{\"states\":{\"wdc\":{\"name\":\"a\",\"borders\":[\"zz\"]},"
      ++ "\"zz\":{\"name\":\"b\",\"borders\":[\"wdc\"]}}}"
  (_, moved, _) <- run "build/elsewhere/build/tour" []
  check "reads the data at run time" (take 1 (lines moved) == ["wdc->zz"])
