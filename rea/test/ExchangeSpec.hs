{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module ExchangeSpec (spec) where

import Commitment.Commitment (Commitment (..))
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Day)
import Importer
import Payload (Payload (AddedCommitment))
import Rea.Calendar (monthOf)
import Rea.Exchange (FollowUp (..), followUp, followUps, links, lookupCommitment)
import Rea.Past (asOf)
import Rea.Position (Position (..), positions)
import Rea.Problem (Problem (..))
import Rea.Schedule (schedule)
import Test.Hspec

-- | Where the volume of Givre et Fils stands at the end of a day.
volumeOn :: Day -> Either Problem FollowUp
volumeOn d = lookupCommitment s givreVolume >>= followUp s (links s)
  where
    s = asOf d importer

spec :: Spec
spec = do
    describe "the volume a customer calls on" $ do
        it "is whole before the first call" $
            volumeOn (day 4 20) `shouldBe` Right (FollowUp 9000 0 0)
        it "is half called after 6 May" $
            volumeOn (day 5 6) `shouldBe` Right (FollowUp 9000 4500 4500)
        it "is called and delivered for 7,200 kg after 20 May: 80 %, with 1,800 kg left" $
            volumeOn (day 5 20) `shouldBe` Right (FollowUp 9000 7200 7200)

    describe "every promise between the importer and that customer" $ do
        let stands = fmap (map (\(c, _, follow) -> (c.uuid, follow))) <$> followUps importer (Just givre) Nothing
        it "lists the volume and what is owed for it, and not the calls made within the volume" $
            fmap (map fst) <$> stands `shouldBe` Right ([], [givreVolume, givreOwes])
        it "gives the volume as followed on its own" $
            lookup givreVolume . snd <$> stands `shouldBe` Right (Just (FollowUp 9000 7200 7200))
        it "names the calls instead of dropping them when their volume was agreed after the day asked" $ do
            let early = AddedCommitment (Importer.promise givreVolume volume (soleil, givre) "9000" (of_ alphonso) (instant 5 1, instant 9 30))
            fmap (map ((.uuid) . fst) . fst) (followUps (asOf (day 4 30) (importerWith [early])) (Just givre) Nothing) `shouldBe` Right [call1]
        it "names an agent the journal does not hold instead of listing nothing" $
            fmap (length . snd) (followUps importer (Just givreVolume) Nothing) `shouldBe` Left (Missing agents givreVolume)

    describe "a pair of commitments" $
        it "is one pair when each side names the other" $
            either
                (expectationFailure . show)
                (\order -> schedule (importerWith [AddedCommitment order{inReturnFor = Just owedA}]) `shouldBe` schedule importer)
                (lookupCommitment importer orderA)

    describe "the position of the importer towards the French State" $ do
        it "names an agent the journal does not hold instead of answering that nothing is owed" $
            positions importer soleil (nth 999) `shouldBe` ([Missing agents (nth 999)], Map.empty)
        it "owes 910.80 for May, and is owed 68.40 more than it owes for June" $
            positions importer soleil france
                `shouldBe` ( []
                           , Map.fromList
                                [ ((monthOf (day 5 1), euro), Position 910.80 0)
                                , ((monthOf (day 6 1), euro), Position 181.50 249.90)
                                ]
                           )

        it "owes 7.20 more for June once the keeper takes 36.00 off its storage: the tax of a credit note goes back" $
            Map.lookup (monthOf (day 6 1), euro) (snd (positions (importerWith creditNote) soleil france))
                `shouldBe` Just (Position 188.70 249.90)
        it "is owed 12.65 for May once a customer returns 230.00 of goods: the tax of a return comes back" $
            Map.lookup (monthOf (day 5 1), euro) (snd (positions (importerWith customerReturn) soleil france))
                `shouldBe` Just (Position 910.80 12.65)

    describe "the position of the importer towards the Swiss State" $
        it "owes 49.40 francs for June and is owed 24.30: francs only, and 25.10 to pay" $
            positions importer soleil switzerland
                `shouldBe` ([], Map.fromList [((monthOf (day 6 1), franc), Position 49.40 24.30)])
