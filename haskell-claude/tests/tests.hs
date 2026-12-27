-- | Run with ../test.sh.  Uses only GHC's bundled packages.
module Main (main) where

import Control.Monad
import Data.Bits
import Data.IORef
import Data.List
import qualified Data.Map.Strict as Map
import qualified Data.Map.Lazy as Lazy
import System.Exit
import System.IO
import System.Process (readProcessWithExitCode)
import System.Timeout (timeout)

import Loader
import Solver

type Graph = [[Int]]

check :: IORef Int -> String -> Bool -> IO ()
check failures name ok = unless ok $ do
  putStrLn ("FAIL: " ++ name)
  modifyIORef failures (+ 1)

valid :: Graph -> Int -> [Int] -> Bool
valid g start path =
  take 1 path == [start]
    && sort path == [0 .. length g - 1]
    && and [b `elem` (g !! a) | (a, b) <- zip path (drop 1 path)]

-- | Exhaustive dynamic programme, for graphs small enough to trust it.
brute :: Graph -> Int -> Bool
brute g start = Lazy.findWithDefault False (bit start, start) table
  where
    n = length g
    full = bit n - 1 :: Int
    -- can a path at v, having visited mask, be completed?
    table = Lazy.fromList
      [ ((m, v), m == full || or [table Lazy.! (setBit m w, w) | w <- g !! v, not (testBit m w)])
      | m <- [1 .. full], v <- [0 .. n - 1], testBit m v ]

fromEdges :: Int -> [(Int, Int)] -> Graph
fromEdges n es =
  [ nub ([b | (a, b) <- es, a == v] ++ [a | (a, b) <- es, b == v]) | v <- [0 .. n - 1] ]

randoms :: Int -> [Int]
randoms = map (`div` 65536) . drop 1 . iterate (\x -> (x * 1103515245 + 12345) `mod` 2147483648)

randomGraph :: Int -> (Int, Graph, Int)
randomGraph seed = case randoms seed of
  (a : b : c : rest) ->
    let n = 1 + a `mod` 10
        density = 15 + b `mod` 60
        pairs = [(i, j) | i <- [0 .. n - 1], j <- [i + 1 .. n - 1]]
    in (n, fromEdges n [p | (p, r) <- zip pairs rest, r `mod` 100 < density], c `mod` n)
  _ -> error "unreachable"

-- | The solver's answer must be a valid path exactly when one should exist.
agrees :: Int -> Graph -> Int -> Bool -> IO Bool
agrees threads g start expected = do
  answer <- timeout 20000000 (findRoute threads g start)
  return $ case answer of
    Just (Just path) -> expected && valid g start path
    Just Nothing -> not expected
    Nothing -> False

mapJson :: [(String, [String])] -> String
mapJson regions = "{\"states\":{" ++ intercalate "," (map entry regions) ++ "}}"
  where entry (c, bs) = show c ++ ":{\"name\":\"x\",\"borders\":" ++ show bs ++ "}"

isLeft' :: Either a b -> Bool
isLeft' = either (const True) (const False)

main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  failures <- newIORef 0
  let ok = check failures
      solves name threads g start expected =
        agrees threads g start expected >>= ok (name ++ ", threads " ++ show threads)

  -- Loader
  ok "loader accepts escapes and extra fields" $
    fmap (Map.map regionName) (parseMap "{\"v\":[1.5e3,true,null],\"states\":{\"a\":{\"name\":\"A\\u00e9\\n\",\"borders\":[]}}}")
      == Right (Map.fromList [("a", "A\233\n")])
  forM_
    [ ("bad JSON", "{\"states\":"), ("trailing text", mapJson [] ++ "x")
    , ("no states", "{}"), ("states not object", "{\"states\":[]}")
    , ("no borders", "{\"states\":{\"a\":{\"name\":\"A\"}}}")
    , ("no name", "{\"states\":{\"a\":{\"borders\":[]}}}")
    , ("border not string", "{\"states\":{\"a\":{\"name\":\"A\",\"borders\":[1]}}}")
    , ("unknown border", mapJson [("a", ["b"])])
    , ("one-way border", mapJson [("a", ["b"]), ("b", [])])
    , ("self border", mapJson [("a", ["a"])])
    , ("repeated border", mapJson [("a", ["b", "b"]), ("b", ["a"])])
    , ("duplicate region", mapJson [("a", []), ("a", [])])
    ] $ \(name, text) -> ok ("loader rejects " ++ name) (isLeft' (parseMap text))
  loadMap "no/such/file" >>= ok "loader reports a missing file" . isLeft'
  us <- loadMap "states.json" >>= either (\e -> putStrLn e >> exitFailure) return
  ok "49 regions" (Map.size us == 49)
  ok "restrict drops outside borders" $
    fmap (Map.map regionBorders) (restrict ["wdc", "md"] us)
      == Right (Map.fromList [("md", ["wdc"]), ("wdc", ["md"])])
  ok "restrict rejects unknown codes" (isLeft' (restrict ["zz"] us))

  -- Solver against brute force
  forM_ [1 .. 3000] $ \seed -> do
    let (_, g, start) = randomGraph seed
        expected = brute g start
    forM_ [1, 4] $ \t -> solves ("random graph " ++ show seed) t g start expected

  -- More than 64 vertices, and hard cases without a route
  let line n = fromEdges n [(i, i + 1) | i <- [0 .. n - 2]]
      grid w h = fromEdges (w * h) $
        [(y * w + x, y * w + x + 1) | y <- [0 .. h - 1], x <- [0 .. w - 2]] ++
        [(y * w + x, y * w + x + w) | y <- [0 .. h - 2], x <- [0 .. w - 1]]
  forM_ [1, 4] $ \t -> do
    forM_ [63, 64, 65, 150] $ \n -> do
      solves ("line of " ++ show n) t (line n) 0 True
      solves ("line from middle of " ++ show n) t (line n) (n `div` 2) False
    solves "10x10 grid" t (grid 10 10) 0 True
    solves "5x5 grid, wrong colour" t (grid 5 5) 1 False
    solves "disconnected" t (fromEdges 4 [(0, 1), (2, 3)]) 0 False
    solves "single vertex" t [[]] 0 True

  -- The real map, from every start, sequentially and in parallel
  let codes = Map.keys us
      index = Map.fromList (zip codes [0 ..])
      g = [map (index Map.!) (regionBorders r) | r <- Map.elems us]
  forM_ [0 .. 48] $ \s -> do
    one <- timeout 20000000 (findRoute 1 g s)
    four <- timeout 20000000 (findRoute 4 g s)
    case (one, four) of
      (Just a, Just b) -> do
        ok ("routes valid from " ++ codes !! s) (all (valid g s) a && all (valid g s) b)
        ok ("threads agree from " ++ codes !! s) ((a == Nothing) == (b == Nothing))
        ok "wdc has a route" (codes !! s /= "wdc" || a /= Nothing)
      _ -> ok ("finishes from " ++ codes !! s) False

  -- The program itself
  let run args = readProcessWithExitCode "./run.sh" args ""
      report args expected = do
        (code, out, _) <- run args
        ok (unwords ("output of" : args)) $ code == ExitSuccess && case lines out of
          [route, time] -> expected route && isTime time
          _ -> False
      isTime t = case words t of
        ["Median", "time:", x, "ms"] -> case break (== '.') x of
          (a@(_ : _), ['.', b, c]) -> all (`elem` ['0' .. '9']) (a ++ [b, c])
          _ -> False
        _ -> False
      fullRoute start route =
        let path = words (map (\c -> if c `elem` "->" then ' ' else c) route)
        in all (`Map.member` index) path
             && route == intercalate "->" path
             && valid g (index Map.! start) (map (index Map.!) path)
  report [] (fullRoute "wdc")
  report ["--threads", "1"] (fullRoute "wdc")
  report ["--threads", "4"] (fullRoute "wdc")
  report ["--threads", "100000"] (fullRoute "wdc")
  report ["--start", "me"] (fullRoute "me")
  report ["--regions", "wdc,md,de"] (== "wdc->md->de")
  report ["--start", "de", "--regions", "wdc,md,de"] (== "de->md->wdc")
  report ["--regions", "wdc,me"] (== "No route exists")
  let custom = "build/custom.json"
  writeFile custom (mapJson [("q", ["rr"]), ("rr", ["q", "s"]), ("s", ["rr"])])
  report ["--file", custom, "--start", "q"] (== "q->rr->s")
  forM_
    [ ["--threads", "0"], ["--threads", "x"], ["--threads"], ["--bogus"]
    , ["--start", "zz"], ["--regions", "md"], ["--regions", "wdc,zz"]
    , ["--file", "no/such/file"] ] $ \args -> do
      (code, out, _) <- run args
      ok (unwords ("rejects" : args)) (code /= ExitSuccess && null out)

  n <- readIORef failures
  if n == 0 then putStrLn "All tests passed" else do
    putStrLn (show n ++ " failures")
    exitFailure
