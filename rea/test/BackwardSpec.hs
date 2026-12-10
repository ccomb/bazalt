{-# LANGUAGE OverloadedRecordDot #-}

{- | What is read around one fact equals what is read from the whole
journal. The links the state keeps as the facts arrive are those the facts
say: after any fact, they equal the ones read again from the whole state.
And what the terms add to one price, read from the happenings around its
commitment, is what the terms of the whole journal add to it.
-}
module BackwardSpec (spec) where

import Arbitrary ()
import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (..))
import Data.Foldable (for_)
import Data.List (inits)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (maybeToList)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.UUID (UUID)
import Importer qualified
import Members qualified
import Payload (Payload (..))
import Rea.Exchange (links)
import Rea.State (Backward (..), State (..), apply, empty)
import Rea.Terms (Addition (..), Outcome (..), addedTo, outcomes)
import Test.Hspec (Spec, it, shouldBe, shouldSatisfy)
import Test.Hspec.QuickCheck (prop)

-- | The same links, read from every commitment and every fulfilment of a state.
readAgain :: State -> Backward
readAgain s =
    Backward
        { givenFor = by [(given, c.uuid) | c <- Map.elems s.commitments, given <- maybeToList c.inReturnFor]
        , madeWithin = by [(broader, c.uuid) | c <- Map.elems s.commitments, broader <- maybeToList c.within]
        , fulfilling = by [(f.commitment, f.event) | f <- Map.elems s.fulfilments]
        , fulfilledBy = by [(f.event, f.commitment) | f <- Map.elems s.fulfilments]
        }
  where
    by :: [(UUID, UUID)] -> Map UUID (Set UUID)
    by pairs = Map.fromListWith Set.union [(from, Set.singleton to) | (from, to) <- pairs]

after :: [Payload] -> State
after = foldl' (flip apply) empty

kept :: [Payload] -> Bool
kept facts = let s = after facts in s.backward == readAgain s

-- | Every way a case's journal can be undone: each event and each commitment taken back, each commitment entered again naming nothing.
undoings :: [Payload] -> [[Payload]]
undoings journal =
    map (\fact -> journal <> [fact]) $
        [RemovedEvent u | u <- Map.keys s.events]
            <> [RemovedCommitment u | u <- Map.keys s.commitments]
            <> [AddedCommitment c{inReturnFor = Nothing, within = Nothing} | c <- Map.elems s.commitments]
            <> [Unfulfilled f | f <- Map.elems s.fulfilments]
  where
    s = after journal

spec :: Spec
spec = do
    it "keeps the links of the two cases as each of their facts arrives" $ do
        all kept (inits Importer.journal) `shouldBe` True
        all kept (inits (Importer.journal <> Importer.creditNote)) `shouldBe` True
        all kept (inits Members.journal) `shouldBe` True

    it "keeps them when an event or a commitment is taken back, and when a commitment is entered again" $ do
        all kept (undoings (Importer.journal <> Importer.creditNote)) `shouldBe` True
        all kept (undoings Members.journal) `shouldBe` True

    it "keeps nothing once every event and every commitment of a case is taken back, the events first or the commitments first" $ do
        let s = after Members.journal
            takings = [RemovedEvent u | u <- Map.keys s.events] <> [RemovedCommitment u | u <- Map.keys s.commitments]
        (after (Members.journal <> takings)).backward `shouldBe` (empty :: State).backward
        (after (Members.journal <> reverse takings)).backward `shouldBe` (empty :: State).backward

    prop "keeps them after any facts" $ \facts -> kept (Importer.journal <> facts)

    it "adds to each price of the two cases what the terms of the whole journal add to it" $ do
        for_ [Importer.journal, Importer.journal <> Importer.creditNote, Members.journal] $ \journal -> do
            let s = after journal
                l = links s
                everywhere = (snd (outcomes s l)).additions
            for_ (Map.elems s.commitments) $ \c -> (c.uuid, addedTo s l c) `shouldBe` (c.uuid, sum [a.amount | a <- everywhere, a.to == c.uuid])
        -- the case does add to prices: the oracle compares more than zeros
        length (snd (outcomes (after Importer.journal) (links (after Importer.journal)))).additions `shouldSatisfy` (> 0)
