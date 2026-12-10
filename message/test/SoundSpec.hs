{- | What the types of the ontology refuse to read: values that would mean
nothing in any journal, whoever wrote them.
-}
module SoundSpec (spec) where

import ContractType.Term (DueStep (..), Effect (AddsToPrice), Share (Share), Term (Term), Trigger (WhenCommitted))
import Data.Aeson (FromJSON, ToJSON, decode, encode)
import Data.Maybe (isJust)
import Data.Ratio ((%))
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Expression.Unary (Operator (Round), Way (Nearest))
import ResourceType.Equivalence (Equivalence (Equivalence))
import Scope (Scope (Anything))
import Test.Hspec (Spec, describe, it, shouldBe)

-- | Whether a value, once written, is read back.
isRead :: forall a. (FromJSON a, ToJSON a) => a -> Bool
isRead value = isJust (decode (encode value) :: Maybe a)

one, other :: UUID
one = UUID.fromWords 0 0 0 1
other = UUID.fromWords 0 0 0 2

cents :: Share
cents = Share (1 % 2) (1 % 100)

spec :: Spec
spec = describe "what the ontology refuses to read" $ do
    it "a share rounded to a step of zero or less" $
        map (isRead . Share (1 % 2)) [1 % 100, 0, -1] `shouldBe` [True, False, False]
    it "a quantity rounded to a step of zero or less" $
        map (isRead . (`Round` Nearest)) [1, 1 % 100, 0, -1] `shouldBe` [True, True, False, False]
    it "a day of the month that no month has" $
        map (isRead . NextDayOfMonth) [1, 31, 0, 32] `shouldBe` [True, True, False, False]
    it "a term that ends before it starts" $
        map (\ended -> isRead (Term one (WhenCommitted Anything) 10 ended (AddsToPrice cents))) [Nothing, Just 10, Just 9] `shouldBe` [True, True, False]
    it "an equivalence worth nothing or less, or from a resource type to itself" $
        map isRead [Equivalence one other 2 0, Equivalence one other 0 0, Equivalence one other (-2) 0, Equivalence one one 2 0] `shouldBe` [True, False, False, False]
