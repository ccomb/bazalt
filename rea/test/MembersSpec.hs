{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

module MembersSpec (spec) where

import Association (processed)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (fromGregorian)
import Data.UUID (UUID)
import EventType.EventType (EventType (..))
import Expression (Expression (Unary))
import Expression.Unary (Operator (Round), Way (Nearest))
import Group.Link qualified as GroupLink
import Importer (fulfils, instant, nth, of_)
import Members
import Payload (Payload (AddedCommitment, Grouped, Ungrouped))
import Rea.Balance (Balance (..), Stocked (..), balances)
import Rea.Due (Way (..))
import Rea.Eval (EvalError (NoResult))
import Rea.Exchange (FollowUp (..), assignedOf, followUp, links, lookupCommitment, lookupEvent, moved, promised, valueOf)
import Rea.Hierarchy (groupsOn)
import Rea.Past (asOf)
import Rea.Problem (Problem (..))
import Rea.Schedule (Row (..), Schedule (..), schedule)
import Rea.Scope (member)
import Rea.State (State (eventTypes), replay)
import Rea.Statement (Account (Account), statement)
import Rea.Statement qualified as Statement (Account (..))
import Test.Hspec

-- | The fee a commitment promises, computed from the groups of the member who owes it.
feeIn :: State -> UUID -> Either Problem Rational
feeIn s owed = lookupCommitment s owed >>= promised s

-- | What a fee amounts to and how much of it is paid, for each of its due dates.
paid :: Schedule -> UUID -> [(Rational, Rational)]
paid book owed = [(row.amount, row.settled) | row <- book.rows, row.commitment == owed]

spec :: Spec
spec = do
    describe "the yearly fee of a member" $ do
        it "is 240 € for Ada: the index 600 of step 7 times the rate 0.4 of full time" $
            feeIn members adaFee `shouldBe` Right 240
        it "is 180 € for Blaise: the index 450 of step 4 times the rate 0.4 of full time" $
            feeIn members blaiseFee `shouldBe` Right 180
        it "is 120 € for Chloé: the index 600 of step 7 times the rate 0.2 of part time" $
            feeIn members chloeFee `shouldBe` Right 120
        it "follows the rate of full time for Ada and Blaise who have it, with nothing else to touch" $ do
            -- the case names no other rate for full time: 0.5 is chosen here
            let raised = membersWith [figure fullTime "Rate" "0.5"]
            map (feeIn raised) [adaFee, blaiseFee, chloeFee] `shouldBe` [Right 300, Right 225, Right 120]

    describe "the rate of full time, 0.5 from 1 January 2027" $ do
        let fees s = map (feeIn s) [adaFee, blaiseFee, chloeFee, adaFee2027]
        it "leaves the fees agreed in 2026 as they are" $
            take 3 (fees (membersWith [rateOf2027])) `shouldBe` [Right 240, Right 180, Right 120]
        it "makes the fee Ada owes for 2027, agreed on 5 January 2027, 300 €: the index 600 times the rate 0.5" $
            feeIn (membersWith [rateOf2027, feeOf2027]) adaFee2027 `shouldBe` Right 300
        it "gives the same fees when the rate of 2027 was written before the one of 2026" $
            fees (writtenFirst rateOf2027 [feeOf2027]) `shouldBe` [Right 240, Right 180, Right 120, Right 300]
        it "lets the rate of 2026 be corrected: the fees of 2026 follow, the one of 2027 does not" $
            fees (membersWith [rateOf2027, feeOf2027, figure fullTime "Rate" "0.45"]) `shouldBe` [Right 270, Right (405 / 2), Right 120, Right 300]
        it "rounds to the euro a fee whose formula says so: 202.50 € is 203 €" $ do
            -- the case rounds no fee: the rule is chosen here
            let roundedFee = nth 970
                toTheEuro = Members.promise roundedFee feeOwed (blaise, jardiniers) (Unary (Round 1 Nearest) fee) (of_ euro) (instant 3 31)
            feeIn (membersWith [figure fullTime "Rate" "0.45", AddedCommitment toTheEuro]) roundedFee `shouldBe` Right 203
        it "leaves without a quantity a fee agreed before any rate of the member's employment type holds, and reports it" $ do
            let s = membersWith doraJoins
            feeIn s doraEarlyFee `shouldBe` Left (NoQuantity doraEarlyFee NoResult)
            feeIn s doraLateFee `shouldBe` Right 60
            (schedule s).problems `shouldContain` [NoQuantity doraEarlyFee NoResult]
        it "lets the rate of 2027 be corrected by naming the same day again" $
            feeIn (membersWith [rateOf2027, feeOf2027, figureFrom (in2027 1 1) fullTime "Rate" "0.6"]) adaFee2027 `shouldBe` Right 360
    describe "Blaise, who moves from step 4 to step 7 on 1 March 2027" $ do
        let fees s = map (feeIn s) [blaiseFee, blaiseFee2027, blaiseFee2028]
            later = [rateOf2027] <> blaiseMoves <> blaiseLaterFees
        it "keeps the fee of 2026 and the fee of 2027, agreed while he was on step 4: 180 € and 225 €" $
            take 2 (fees (membersWith later)) `shouldBe` [Right 180, Right 225]
        it "owes for 2028, agreed on 5 January 2028, the fee of step 7: 600 times 0.5, 300 €" $
            feeIn (membersWith later) blaiseFee2028 `shouldBe` Right 300
        it "owes the same fees when his move was written before everything else" $
            fees (replay (map processed (blaiseMoves <> journal <> [rateOf2027] <> blaiseLaterFees))) `shouldBe` [Right 180, Right 225, Right 300]
        it "is on one step each day: step 4 until the last day of February 2027, step 7 from 1 March" $ do
            let s = membersWith blaiseMoves
                steps on = filter (`elem` [step4, step7]) (groupsOn on s blaise)
            map steps [fromGregorian 2027 2 28, fromGregorian 2027 3 1] `shouldBe` [[step4], [step7]]
        it "moves on every day, the past included, when no day is given: the three fees follow" $
            fees (membersWith (later <> [Ungrouped (GroupLink.Link agents blaise step4 0), Grouped (GroupLink.Link agents blaise step7 0)]))
                `shouldBe` [Right 240, Right 300, Right 300]
    describe "the memberships granted on 5 January" $ do
        let s = asOf (day 1 5) members
            (missing, stock) = balances s
        it "give each of the three members one membership" $
            (missing, [Map.lookup (who, Kind membership) stock | who <- [ada, blaise, chloe]])
                `shouldBe` ([], replicate 3 (Just (Balance 1 0)))
        it "are each worth the fee owed in return" $
            [lookupEvent s granted >>= valueOf s (links s) | granted <- [adaGranted, blaiseGranted, chloeGranted]]
                `shouldBe` [Right [(euro, 240)], Right [(euro, 180)], Right [(euro, 120)]]
        it "can be received by a person, not by an association" $
            (\kind -> [member s agents who kind.receivers | who <- [ada, jardiniers]]) <$> Map.lookup membershipGranted s.eventTypes
                `shouldBe` Just [True, False]

    describe "Ada's fee between her two payments" $
        it "is paid for 100 € of its 240 € on 31 January" $
            paid (schedule (asOf (day 1 31) members)) adaFee `shouldBe` [(240, 100)]

    describe "what the association knows on 31 March" $ do
        let s = asOf (day 3 31) members
            book = schedule s
            (missing, stock) = balances s
        it "has the 240 € of Ada's fee, with nothing left to pay" $
            paid book adaFee `shouldBe` [(240, 240)]
        it "has the 180 € of Blaise's fee, with nothing left to pay" $
            paid book blaiseFee `shouldBe` [(180, 180)]
        it "has nothing of Chloé's fee: 120 € are left to pay" $
            paid book chloeFee `shouldBe` [(120, 0)]
        it "has no problem to report" $
            book.problems `shouldBe` []
        it "follows the 180 € paid on Blaise's fee, which promises 180 €" $
            (lookupCommitment s blaiseFee >>= followUp s (links s)) `shouldBe` Right (FollowUp 180 0 180)
        it "finds the 20 € Blaise paid in excess: what his payment moved beyond what is assigned to his fee" $
            (lookupEvent s blaisePaid >>= \e -> subtract (assignedOf (links s) e) <$> moved s e) `shouldBe` Right 20
        it "has every fee falling due on 31 March" $
            [row.due | row <- book.rows, row.commitment `elem` [adaFee, blaiseFee, chloeFee]] `shouldBe` replicate 3 (day 3 31)
        it "has received 440 €" $
            (missing, Map.lookup (jardiniers, Kind euro) stock) `shouldBe` ([], Just (Balance 440 0))
        it "has, in one statement, what each member owes, has paid towards it, and has paid in excess" $
            -- partner, resource type, way, promised, settled, handed over beyond any promise
            fmap (filter ((== euro) . (.resourceType))) (statement s jardiniers)
                `shouldBe` ([], [Account ada euro Receives 240 240 0, Account blaise euro Receives 180 180 20, Account chloe euro Receives 120 0 0])
        it "counts as paid in excess what Blaise paid towards a fee that has since become smaller" $ do
            -- the case names no other index for step 4: 375 is chosen here, which makes his fee 150 €
            let (problems, accounts) = statement (asOf (day 3 31) (membersWith [figure step4 "Index" "375"])) jardiniers
            filter ((== blaise) . (.partner)) accounts `shouldContain` [Account blaise euro Receives 150 150 50]
            problems `shouldBe` [Overfulfilled blaiseFee 30]
        it "has nothing paid in excess once Blaise's whole payment is assigned to a fee corrected to 202.50 €" $ do
            let (problems, accounts) = statement (membersWith [figure fullTime "Rate" "0.45", fulfils blaisePaid blaiseFee 200]) jardiniers
            filter ((== blaise) . (.partner)) accounts `shouldContain` [Account blaise euro Receives (405 / 2) 200 0]
            problems `shouldBe` []
        it "reports a payment assigned for more than it moved, which would settle more than was paid" $ do
            let (problems, accounts) = statement (membersWith [fulfils blaisePaid chloeFee 120]) jardiniers
            problems `shouldBe` [NotWhollyAssigned blaisePaid 200 300]
            sum [a.unpromised | a <- accounts, a.partner == blaise] `shouldBe` 0
        it "has, in the same statement, the membership it owed each member and has granted" $
            filter ((== membership) . (.resourceType)) (snd (statement s jardiniers))
                `shouldBe` [Account who membership Provides 1 1 0 | who <- [ada, blaise, chloe]]
        it "has received 240 € from Ada, 200 € from Blaise and nothing from Chloé" $
            [Map.lookup (who, Kind euro) stock | who <- [ada, blaise, chloe]]
                `shouldBe` [Just (Balance (-240) 0), Just (Balance (-200) 0), Nothing]
