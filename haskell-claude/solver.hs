{-# LANGUAGE BangPatterns #-}
-- | Hamiltonian path search from a fixed start.  Vertices are 0 .. n-1.
--
-- Depth-first search over bit sets with:
--
--   * a block-cut tree test that rejects positions which cannot be completed,
--   * Warnsdorff move ordering (most constrained neighbour first),
--   * memory of positions already proven to be dead ends.
module Solver (findRoute) where

import Control.Concurrent
import Control.Exception
import Data.Array
import Data.Bits
import Data.IORef
import Data.List (sortOn)
import qualified Data.Set as Set
import Data.Word (Word64)

-- | Vertex sets: a machine word when the map fits, unbounded otherwise.
class (Bits s, Ord s) => VertexSet s where
  lowest :: s -> Int          -- ^ smallest member of a non-empty set

instance VertexSet Word64 where
  lowest = countTrailingZeros

instance VertexSet Integer where
  lowest s = go 0 where go !i = if testBit s i then i else go (i + 1)

type Adj s = Array Int s

-- | Positions (unvisited set, current vertex) known to have no completion.
type Dead s = Set.Set (s, Int)

deadLimit :: Int
deadLimit = 500000

members :: VertexSet s => s -> [Int]
members s
  | s == zeroBits = []
  | otherwise = let v = lowest s in v : members (clearBit s v)

-- | Can a path starting at @cur@ possibly cover all of @left@ (non-empty)?
--
-- It needs the block-cut tree of the graph on @left + cur@ to be a single chain
-- with @cur@ in an end block.  In a depth-first search rooted at @cur@ that
-- means: everything is reached, the root has one child, and there is only one
-- leaf block.  This covers disconnection and multiple dead ends.
feasible :: VertexSet s => Adj s -> s -> Int -> Bool
feasible adj left cur
  | first == zeroBits = False
  | otherwise =
      case visit (bit cur) c (bit cur .|. bit c) 0 of
        Nothing -> False
        Just (Visit seen _ _ _) -> seen == verts
  where
    verts = setBit left cur
    first = adj ! cur .&. left
    c = lowest first

    -- visit ancestors vertex seen leaves
    visit !above !u !seen0 !leaves0 = loop seen0 (adj ! u) False leaves0
      where
        below = above .|. bit u
        loop !seen !nbrs !hasBlock !leaves
          | next == zeroBits = Just (Visit seen nbrs hasBlock leaves)
          | otherwise = do
              let w = lowest next
              Visit seen' nbrs' inner leaves' <- visit below w (setBit seen w) leaves
              if nbrs' .&. above == zeroBits
                then do -- the subtree of w cannot bypass u: a block ends here
                  let !total = if inner then leaves' else leaves' + 1
                  if total > (1 :: Int)
                    then Nothing
                    else loop seen' (nbrs .|. nbrs') True total
                else loop seen' (nbrs .|. nbrs') (hasBlock || inner) leaves'
          where next = adj ! u .&. verts .&. complement seen
{-# INLINABLE feasible #-}

data Visit s = Visit !s !s !Bool !Int   -- seen, neighbours, has block, leaves

-- | Onward moves, most constrained first.
moves :: VertexSet s => Adj s -> s -> Int -> [Int]
moves adj left cur =
  sortOn (\v -> popCount (adj ! v .&. left)) (members (adj ! cur .&. left))
{-# INLINABLE moves #-}

-- | Either the grown set of dead positions, or the path from @cur@ onwards.
search :: VertexSet s => Adj s -> s -> Int -> Dead s -> Either (Dead s) [Int]
search adj !left !cur dead
  | left == zeroBits = Right [cur]
  | Set.member (left, cur) dead || not (feasible adj left cur) = Left dead
  | otherwise = try' dead (moves adj left cur)
  where
    try' !d [] = Left (if Set.size d < deadLimit then Set.insert (left, cur) d else d)
    try' !d (v : vs) =
      case search adj (clearBit left v) v d of
        Right path -> Right (cur : path)
        Left d' -> try' d' vs
{-# INLINABLE search #-}

-- | A partial route: unvisited set, current vertex, earlier vertices reversed.
data Task s = Task !s !Int [Int]

-- | Split the search tree into at least @want@ subtrees, keeping search order.
split :: VertexSet s => Adj s -> Int -> [Task s] -> Either [Int] [Task s]
split adj want tasks
  | (Task _ cur path : _) <- filter done tasks = Left (reverse (cur : path))
  | null tasks || length tasks >= want = Right tasks
  | otherwise = split adj want (concatMap expand tasks)
  where
    done (Task left _ _) = left == zeroBits
    expand (Task left cur path)
      | feasible adj left cur =
          [Task (clearBit left v) v (cur : path) | v <- moves adj left cur]
      | otherwise = []
{-# INLINABLE split #-}

-- | Workers on separate capabilities take subtrees from a shared queue.
parallel :: VertexSet s => Int -> Adj s -> Task s -> IO (Maybe [Int])
parallel threads adj root =
  case split adj (threads * 32) [root] of
    Left path -> return (Just path)
    Right tasks -> do
      queue <- newIORef tasks
      results <- newEmptyMVar
      let pop = atomicModifyIORef' queue $ \ts -> case ts of
            [] -> ([], Nothing)
            (t : rest) -> (rest, Just t)
          work dead = pop >>= \next -> case next of
            Nothing -> return Nothing
            Just (Task left cur path) -> do
              outcome <- evaluate (search adj left cur dead)
              case outcome of
                Right rest -> return (Just (reverse path ++ rest))
                Left dead' -> work dead'
          spawn i = mask_ $ forkOnWithUnmask i $ \unmask ->
            try (unmask (work Set.empty)) >>= putMVar results
          collect 0 = return Nothing
          collect k = takeMVar results >>= \r -> case r of
            Left e -> throwIO (e :: SomeException)
            Right Nothing -> collect (k - 1 :: Int)
            Right found -> return found
      bracket (mapM spawn [0 .. threads - 1]) (mapM_ killThread) $ \_ ->
        collect threads
{-# INLINABLE parallel #-}

solve :: VertexSet s => Int -> Adj s -> Int -> Int -> IO (Maybe [Int])
solve threads adj n start
  | threads > 1 && left /= zeroBits = parallel threads adj (Task left start [])
  | otherwise = evaluate (either (const Nothing) Just (search adj left start Set.empty))
  where left = foldr (\v s -> setBit s v) zeroBits [v | v <- [0 .. n - 1], v /= start]
{-# SPECIALIZE solve :: Int -> Adj Word64 -> Int -> Int -> IO (Maybe [Int]) #-}

-- | @findRoute threads neighbours start@ returns a path visiting every vertex
-- once, or 'Nothing' if there is none.  @neighbours@ must be symmetric.
findRoute :: Int -> [[Int]] -> Int -> IO (Maybe [Int])
findRoute threads neighbours start
  | n <= 64 = solve threads (table :: Adj Word64) n start
  | otherwise = solve threads (table :: Adj Integer) n start
  where
    n = length neighbours
    table :: VertexSet s => Adj s
    table = listArray (0, n - 1) [foldl setBit zeroBits vs | vs <- neighbours]
{-# NOINLINE findRoute #-}
