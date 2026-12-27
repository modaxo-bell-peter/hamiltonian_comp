-- | Command-line options and output formatting.
module Cli
  ( Options (..)
  , usage
  , parseArgs
  , formatRoute
  , median
  , formatMedian
  ) where

import Data.List (intercalate, sort)
import Loader (Code)
import Text.Printf (printf)

data Options = Options
  { optStart :: Code
  , optRegions :: Maybe [Code]
  , optData :: Maybe FilePath
  }
  deriving (Eq, Show)

usage :: String
usage =
  "usage: run.sh [START] [--start CODE] [--regions CODE,CODE,...] [--data FILE]"

parseArgs :: [String] -> Either String Options
parseArgs = go (Options "wdc" Nothing Nothing)
  where
    go o [] = Right o
    go o ("--start" : code : more) = go o {optStart = code} more
    go o ("--regions" : list : more) =
      go o {optRegions = Just (splitCommas list)} more
    go o ("--data" : path : more) = go o {optData = Just path} more
    go _ (flag@('-' : _) : _) = Left ("bad or incomplete option " ++ flag)
    go o (code : more) = go o {optStart = code} more
    splitCommas = words . map (\c -> if c == ',' then ' ' else c)

formatRoute :: Maybe [Code] -> String
formatRoute = maybe "No route exists" (intercalate "->")

median :: [Double] -> Double
median [] = error "median of no samples"
median samples = (sorted !! ((n - 1) `div` 2) + sorted !! (n `div` 2)) / 2
  where
    sorted = sort samples
    n = length samples

formatMedian :: Double -> String
formatMedian = printf "Median time: %.2f ms"
