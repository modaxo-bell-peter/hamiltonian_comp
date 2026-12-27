{-# OPTIONS_GHC -fno-full-laziness -fno-cse #-}
-- | Command line, output and timing.  (The flags above stop GHC sharing one
-- search result between the timed runs.)
module Main (main) where

import Control.Concurrent (setNumCapabilities)
import Control.Exception (evaluate)
import Control.Monad
import Data.List (elemIndex, intercalate, sort)
import qualified Data.Map.Strict as Map
import GHC.Clock (getMonotonicTimeNSec)
import GHC.Conc (getNumProcessors)
import System.Environment (getArgs)
import System.Exit
import System.IO
import Text.Printf (printf)
import Text.Read (readMaybe)

import Loader
import Solver

data Options = Options
  { optThreads :: Int
  , optStart   :: String
  , optRegions :: Maybe [String]
  , optFile    :: FilePath
  }

usage :: String
usage = "usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]"

parseArgs :: Options -> [String] -> Either String Options
parseArgs o [] = Right o
parseArgs o ("--threads" : v : rest) = case readMaybe v :: Maybe Integer of
  Just n | n >= 1 -> parseArgs o { optThreads = fromInteger (min n 1024) } rest
  _ -> Left ("--threads needs a positive integer, not \"" ++ v ++ "\"")
parseArgs o ("--start" : v : rest) = parseArgs o { optStart = v } rest
parseArgs o ("--regions" : v : rest) = parseArgs o { optRegions = Just (commas v) } rest
  where commas s = filter (not . null) (words (map (\c -> if c == ',' then ' ' else c) s))
parseArgs o ("--file" : v : rest) = parseArgs o { optFile = v } rest
parseArgs _ (a : _) = Left ("bad or incomplete argument \"" ++ a ++ "\"\n" ++ usage)

die' :: String -> IO a
die' msg = hPutStrLn stderr ("error: " ++ msg) >> exitFailure

orDie :: Either String a -> IO a
orDie = either die' return

runs :: Int
runs = 10

main :: IO ()
main = do
  args <- getArgs
  options <- orDie (parseArgs (Options 1 "wdc" Nothing "states.json") args)
  full <- loadMap (optFile options) >>= orDie
  regions <- orDie (maybe (Right full) (`restrict` full) (optRegions options))

  let codes = Map.keys regions
      index = Map.fromList (zip codes [0 ..])
      neighbours = [map (index Map.!) (regionBorders r) | r <- Map.elems regions]
  start <- maybe (die' ("start region \"" ++ optStart options ++ "\" is not on the map"))
                 return (elemIndex (optStart options) codes)
  _ <- evaluate (sum (map sum neighbours))   -- build the input outside the timer

  processors <- getNumProcessors
  let threads = min (optThreads options) processors
  setNumCapabilities threads

  results <- forM [1 .. runs] $ \_ -> do
    before <- getMonotonicTimeNSec
    route <- findRoute threads neighbours start
    _ <- evaluate (maybe 0 sum route)
    after <- getMonotonicTimeNSec
    return (concat route, fromIntegral (after - before) / 1e6 :: Double)

  putStrLn $ case concatMap fst (take 1 results) of
    [] -> "No route exists"
    path -> intercalate "->" (map (Map.fromList (zip [0 ..] codes) Map.!) path)

  let times = sort (map snd results)
      median = (times !! ((runs - 1) `div` 2) + times !! (runs `div` 2)) / 2
  printf "Median time: %.2f ms\n" median
