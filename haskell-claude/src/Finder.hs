-- | Finding a Hamiltonian path: a route from a given region that visits every
-- region exactly once.
--
-- This is a depth-first backtracking search. The set of unvisited regions is a
-- bit set, so it is cheap to copy, and backtracking is just returning from a
-- function. A branch is abandoned as soon as the unvisited regions can no
-- longer be covered by a single path (see 'feasible').
module Finder
  ( findRoute
  , findRouteWide
  ) where

import Data.Array (Array, listArray, (!))
import Data.Bits
import Data.List (sortOn)
import qualified Data.Map.Strict as Map
import Data.Word (Word64)
import GHC.Num.Integer (integerLog2)
import Loader (Borders, Code)

-- | A set of region numbers.
class Bits s => VertexSet s where
  -- | The smallest member of a non-empty set.
  lowest :: s -> Int

instance VertexSet Word64 where
  lowest = countTrailingZeros
  {-# INLINE lowest #-}

instance VertexSet Integer where
  lowest s = fromIntegral (integerLog2 (s .&. negate s))
  {-# INLINE lowest #-}

-- | The route from @start@ through every region of the map, if there is one.
-- Maps of up to 64 regions use a machine word as the set; larger ones use
-- 'Integer'. An unknown start has no route.
findRoute :: Borders -> Code -> Maybe [Code]
findRoute borders
  | Map.size borders <= 64 = findWith (0 :: Word64) borders
  | otherwise = findRouteWide borders

-- | 'findRoute' using unbounded sets, whatever the size of the map.
findRouteWide :: Borders -> Code -> Maybe [Code]
findRouteWide = findWith (0 :: Integer)

findWith :: VertexSet s => s -> Borders -> Code -> Maybe [Code]
findWith none borders start = do
  first <- Map.lookupIndex start borders
  let size = Map.size borders
      bitsOf = foldl' (\s c -> setBit s (Map.findIndex c borders)) none
      adjacency = listArray (0, size - 1) (map bitsOf (Map.elems borders))
      others = clearBit (foldl' setBit none [0 .. size - 1]) first
  if feasible adjacency first others
    then map (\i -> fst (Map.elemAt i borders)) . (first :)
           <$> search adjacency first others
    else Nothing
{-# SPECIALIZE findWith :: Word64 -> Borders -> Code -> Maybe [Code] #-}

-- | Extend a path ending at @here@ to cover all of @unvisited@.
search :: VertexSet s => Array Int s -> Int -> s -> Maybe [Int]
search adjacency here unvisited
  | unvisited == zeroBits = Just []
  | otherwise = firstJust (map step ordered)
  where
    -- Warnsdorff's rule: try the region with the fewest ways onward first.
    ordered = sortOn onward (members (adjacency ! here .&. unvisited))
    onward v = popCount (adjacency ! v .&. unvisited)
    step next
      | feasible adjacency next rest =
          (next :) <$> search adjacency next rest
      | otherwise = Nothing
      where
        rest = clearBit unvisited next
    firstJust [] = Nothing
    firstJust (Nothing : more) = firstJust more
    firstJust (found : _) = found
{-# SPECIALIZE search :: Array Int Word64 -> Int -> Word64 -> Maybe [Int] #-}

-- | Necessary conditions for a path that starts at @here@ and then covers
-- exactly @rest@:
--
--   * at most one region in @rest@ is a dead end (it must be where we finish);
--   * @rest@ is connected, and @here@ borders it;
--   * removing any one region @v@ of @rest@ strands at most one connected
--     group away from @here@, because the path can pass through @v@ only once.
feasible :: VertexSet s => Array Int s -> Int -> s -> Bool
feasible adjacency here rest
  | rest == zeroBits = True
  | otherwise =
      adjacency ! here .&. rest /= zeroBits
        && atMostOne (filter deadEnd inside)
        && connected rest
        && all passable inside
  where
    inside = members rest
    whole = setBit rest here
    deadEnd v = popCount (adjacency ! v .&. whole) <= 1
    atMostOne (_ : _ : _) = False
    atMostOne _ = True
    connected s = s == zeroBits || reach adjacency s (bit (lowest s)) == s
    passable v =
      let others = clearBit whole v
          near = reach adjacency others (bit here)
       in connected (others .&. complement near)
{-# SPECIALIZE feasible :: Array Int Word64 -> Int -> Word64 -> Bool #-}

-- | Flood fill: everything in @within@ that can be reached from @seed@.
reach :: VertexSet s => Array Int s -> s -> s -> s
reach adjacency within seed = go seed seed
  where
    go seen frontier
      | frontier == zeroBits = seen
      | otherwise =
          let v = lowest frontier
              new = adjacency ! v .&. within .&. complement seen
           in go (seen .|. new) (clearBit frontier v .|. new)
{-# SPECIALIZE reach :: Array Int Word64 -> Word64 -> Word64 -> Word64 #-}

members :: VertexSet s => s -> [Int]
members s
  | s == zeroBits = []
  | otherwise = let v = lowest s in v : members (clearBit s v)
{-# INLINE members #-}
