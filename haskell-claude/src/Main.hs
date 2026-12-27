{-# OPTIONS_GHC -fno-full-laziness -fno-cse #-}

-- The options above stop GHC from computing the route once and sharing it
-- between the timed runs.
module Main (main) where

import Cli
import Control.Exception (IOException, evaluate, try)
import Control.Monad (replicateM, unless)
import Data.IORef (IORef, newIORef, readIORef)
import qualified Data.Map.Strict as Map
import Finder (findRoute)
import GHC.Clock (getMonotonicTimeNSec)
import Loader
import System.Environment (getArgs, getExecutablePath)
import System.Exit (exitFailure)
import System.FilePath (takeDirectory, (</>))
import System.IO (hPutStrLn, stderr)

runs :: Int
runs = 10

main :: IO ()
main = do
  options <- getArgs >>= either (die . (++ "\n" ++ usage)) pure . parseArgs
  -- The binary lives in <project>/build, next to which is states.json.
  path <- case optData options of
    Just given -> pure given
    Nothing -> do
      exe <- getExecutablePath
      pure (takeDirectory (takeDirectory exe) </> "states.json")
  loaded <- try (loadBorders path)
  everything <- case loaded of
    Left e -> die (show (e :: IOException))
    Right result -> either (die . ((path ++ ": ") ++)) pure result
  borders <-
    either die pure $
      maybe (Right everything) (`restrict` everything) (optRegions options)
  let start = optStart options
  unless (Map.member start borders) $
    die ("start " ++ show start ++ " is not among the regions")

  input <- newIORef (borders, start)
  (route, firstTime) <- timed input
  others <- replicateM (runs - 1) (timed input)
  putStrLn (formatRoute route)
  putStrLn (formatMedian (median (firstTime : map snd others)))

-- | One run of the finder, with the time it took in milliseconds.
timed :: IORef (Borders, Code) -> IO (Maybe [Code], Double)
timed input = do
  (borders, start) <- readIORef input
  before <- getMonotonicTimeNSec
  route <- evaluate (findRoute borders start)
  -- Force every element, so that no work is left until after the clock stops.
  _ <- evaluate (maybe 0 (sum . map length) route)
  after <- getMonotonicTimeNSec
  pure (route, fromIntegral (after - before) / 1e6)
{-# NOINLINE timed #-}

die :: String -> IO a
die message = do
  hPutStrLn stderr ("error: " ++ message)
  exitFailure
