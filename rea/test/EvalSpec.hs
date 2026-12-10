{-# LANGUAGE OverloadedStrings #-}

module EvalSpec (spec) where

import Association
import Data.Ratio ((%))
import Data.Time.Calendar (Day, fromGregorian)
import Expression (Expression (..))
import Expression.Binary qualified as B
import Expression.Deeplink (DeepLink (..))
import Expression.Observable (Observable (..))
import Expression.Unary qualified as U
import Expression.ValueSelection (ValueSelection (..))
import Group.Group (Group (Group))
import Group.Link qualified as GroupLink
import Payload (Payload (..))
import Rea.Calendar (startOf)
import Rea.Eval (EvalError (..), decimal, eval, fraction, number)
import Rea.Eval qualified as Eval
import Scope (Scope (..))
import Test.Hspec (Spec, describe, it, shouldBe)
import Typed.Type qualified as TType
import Value.Value (Value (Value))

constant :: Rational -> Expression
constant = Leaf . Constant . fraction

-- | The day the examples read the figures on: none of them says when it holds from, so any day does.
today :: Day
today = fromGregorian 2026 1 5

spec :: Spec
spec = do
    describe "the membership fee" $ do
        it "is the rate of the member's working time times the index of the member's step" $
            eval association today alixMembership fee `shouldBe` Right 240
        it "is the same when read from the value written on the membership" $
            eval association today alixMembership (Leaf (ObsValue (SelectedValue events alixMembership "Fee"))) `shouldBe` Right 240
        it "has no result once the member has left the step" $
            eval (after [Ungrouped (GroupLink.Link agents alix step3 0)]) today alixMembership fee `shouldBe` Left NoResult
        it "has several results when the member is in two steps" $ do
            let step4 = nth 25
                twoSteps =
                    after
                        [ DefinedGroup (Group TType.Group step4 step Nothing (HasType agents))
                        , AddedValue (Value groups step4 "Index" (Leaf (Constant "650")) 0)
                        , Grouped (GroupLink.Link agents alix step4 0)
                        ]
            eval twoSteps today alixMembership fee `shouldBe` Left SeveralResults
        it "has no result for an item that is not a membership" $
            eval association today alix fee `shouldBe` Left NoResult
    describe "an expression" $ do
        let value = eval association today alix
        it "adds, multiplies, negates and inverts exactly" $ do
            value (Binary B.Add (constant (1 % 3)) (constant (1 % 6))) `shouldBe` Right (1 % 2)
            value (Binary B.Multiply (Leaf (Constant "0.1")) (Leaf (Constant "3"))) `shouldBe` Right (3 % 10)
            value (Unary U.Neg (constant 5)) `shouldBe` Right (-5)
            value (Unary U.Inv (constant 4)) `shouldBe` Right (1 % 4)
        it "rounds to the nearest multiple of a step, a half going away from zero" $ do
            value (Unary (U.Round 1 U.Nearest) (Leaf (Constant "202.5"))) `shouldBe` Right 203
            value (Unary (U.Round 1 U.Nearest) (Leaf (Constant "202.49"))) `shouldBe` Right 202
            value (Unary (U.Round 1 U.Nearest) (Leaf (Constant "-202.5"))) `shouldBe` Right (-203)
            value (Unary (U.Round (1 % 100) U.Nearest) (constant (1 % 3))) `shouldBe` Right (33 % 100)
            value (Unary (U.Round 5 U.Nearest) (constant 12)) `shouldBe` Right 10

        it "rounds up to the multiple above, and down to the one below" $ do
            let to way = value . Unary (U.Round 1 way) . Leaf . Constant
            map (to U.Up) ["202.01", "202", "-202.5"] `shouldBe` [Right 203, Right 202, Right (-202)]
            map (to U.Down) ["202.99", "202", "-202.5"] `shouldBe` [Right 202, Right 202, Right (-203)]
            value (Unary (U.Round (1 % 100) U.Up) (constant (1 % 3))) `shouldBe` Right (34 % 100)
        it "refuses to round to a step that is not above zero" $
            map (\to -> value (Unary (U.Round to U.Nearest) (constant 5))) [0, -1] `shouldBe` [Left NoStep, Left NoStep]
        it "refuses to invert zero" $
            value (Unary U.Inv (constant 0)) `shouldBe` Left DivisionByZero
        it "refuses what is not a number, and says what was typed" $
            value (Leaf (Variable "Rate" "a lot")) `shouldBe` Left (NotANumber "a lot")
        it "refuses a value that was not chosen or that is gone" $ do
            value (Leaf (ObsValue UndefinedValue)) `shouldBe` Left Undefined
            value (Leaf (ObsValue (SelectedValue agents alix "Age"))) `shouldBe` Left (ValueGone "Age")
        it "says that a value holds from a later day only" $ do
            let later = after [AddedValue (Value agents alix "Age" (Leaf (Constant "40")) (startOf (fromGregorian 2026 6 1)))]
            eval later today alix (Leaf (ObsValue (SelectedValue agents alix "Age"))) `shouldBe` Left (NotYet "Age")
            eval later (fromGregorian 2026 6 1) alix (Leaf (ObsValue (SelectedValue agents alix "Age"))) `shouldBe` Right 40
        it "refuses a link that ends nowhere" $
            value (Leaf (ObsLink Null)) `shouldBe` Left NoResult
        it "takes the chosen side of a choice, and refuses a choice not made" $ do
            let choice = B.Or "Discount" "" . Just
            value (Binary (choice True) (constant 1) (constant 2)) `shouldBe` Right 1
            value (Binary (choice False) (constant 1) (constant 2)) `shouldBe` Right 2
            value (Binary (B.Or "Discount" "" Nothing) (constant 1) (constant 2)) `shouldBe` Left (NoChoice "Discount")
        it "falls back on the second expression when the first has no value" $ do
            value (Binary B.Otherwise (Leaf (ObsValue UndefinedValue)) (constant 2)) `shouldBe` Right 2
            value (Binary B.Otherwise (constant 1) (constant 2)) `shouldBe` Right 1
        it "reports the first failure of an operation" $
            value (Binary B.Add (Leaf (ObsValue UndefinedValue)) (Leaf (Constant "?"))) `shouldBe` Left Undefined
        it "refuses a value that needs its own result" $ do
            let age = Leaf (ObsValue (SelectedValue agents alix "Age"))
                direct = after [AddedValue (Value agents alix "Age" age 0)]
                throughALink = after [AddedValue (Value agents alix "Age" (Leaf (ObsLink (EndPoint (HasType agents) "Age"))) 0)]
            eval direct today alix age `shouldBe` Left (Circular "Age")
            eval throughALink today alix age `shouldBe` Left (Circular "Age")
        it "refuses two values that need each other wherever it starts, even when each has a fallback" $ do
            let valueOf name = Leaf (ObsValue (SelectedValue agents alix name))
                needingEachOther =
                    after
                        [ AddedValue (Value agents alix "A" (Binary B.Otherwise (valueOf "B") (constant 1)) 0)
                        , AddedValue (Value agents alix "B" (Binary B.Otherwise (valueOf "A") (constant 2)) 0)
                        , AddedValue (Value agents alix "C" (valueOf "A") 0)
                        ]
            eval needingEachOther today alix (valueOf "A") `shouldBe` Left (Circular "A")
            eval needingEachOther today alix (valueOf "B") `shouldBe` Left (Circular "B")
            eval needingEachOther today alix (valueOf "C") `shouldBe` Left (Circular "A")
        it "says each failure in a sentence" $
            Eval.describe (NotANumber "a lot") `shouldBe` "\"a lot\" is not a number. It should look like an integer, a decimal, a fraction or a percentage."
    describe "a typed number" $ do
        it "is an integer, a fraction, a decimal or a percentage" $ do
            number "600" `shouldBe` Just 600
            number "-7" `shouldBe` Just (-7)
            number "+7" `shouldBe` Just 7
            number "1/3" `shouldBe` Just (1 % 3)
            number "0.4" `shouldBe` Just (2 % 5)
            number "0,4" `shouldBe` Just (2 % 5)
            number ".5" `shouldBe` Just (1 % 2)
            number "40%" `shouldBe` Just (2 % 5)
            number "2.5%" `shouldBe` Just (1 % 40)
        it "is nothing else" $ do
            number "" `shouldBe` Nothing
            number "a lot" `shouldBe` Nothing
            number " 5" `shouldBe` Nothing
            number "1/0" `shouldBe` Nothing
            number "1/2/3" `shouldBe` Nothing
            number "1.2.3" `shouldBe` Nothing
            number "0x10" `shouldBe` Nothing
            number "%" `shouldBe` Nothing
    describe "a number shown" $ do
        it "is a fraction, or an integer when it is one" $ do
            fraction 240 `shouldBe` "240"
            fraction (2 % 5) `shouldBe` "2/5"
            fraction (-1 % 3) `shouldBe` "-1/3"
        it "is a decimal written as a browser writes it" $ do
            decimal 5 `shouldBe` "5"
            decimal (1 % 2) `shouldBe` "0.5"
            decimal (-3 % 2) `shouldBe` "-1.5"
            decimal (1 % 3) `shouldBe` "0.3333333333333333"
            decimal 0 `shouldBe` "0"
            decimal 1200 `shouldBe` "1200"
            decimal (123456 % 1000) `shouldBe` "123.456"
            decimal (1 % 1000000) `shouldBe` "0.000001"
            decimal (1 % 10000000) `shouldBe` "1e-7"
            decimal (15 % 100000000) `shouldBe` "1.5e-7"
            decimal (10 ^ (20 :: Int)) `shouldBe` "100000000000000000000"
            decimal (10 ^ (21 :: Int)) `shouldBe` "1e+21"
