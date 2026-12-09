module ScopeSpec (spec) where

import AgentType.AgentType (AgentType (AgentType))
import Association
import Hierarchy.Type qualified as HType
import Payload (Payload (..))
import Rea.Hierarchy (isAscendantOf, lineage)
import Rea.Scope (contains, member)
import Scope (Scope (..))
import Test.Hspec (Spec, it, shouldBe)

spec :: Spec
spec = do
    it "puts a person among the agents of type Person, not among those of type Association" $ do
        member association agents alix (HasUserType agents person) `shouldBe` True
        member association agents alix (HasUserType agents associationType) `shouldBe` False
    it "puts a child type in the scope of its parent, not the parent in the scope of the child" $ do
        member association agentTypes volunteer (HasUserType agentTypes person) `shouldBe` True
        member association agentTypes person (HasUserType agentTypes volunteer) `shouldBe` False
    it "puts an item in the scope of its kind only" $ do
        member association agents alix (HasType agents) `shouldBe` True
        member association agents alix (HasType groups) `shouldBe` False
    it "puts an item in its own scope and in no other item's" $ do
        member association agents alix (IsItem agents alix) `shouldBe` True
        member association agents alix (IsItem agents hillWalkers) `shouldBe` False
    it "puts everything in Anything and nothing in Empty" $ do
        member association agents alix Anything `shouldBe` True
        member association agents alix Empty `shouldBe` False
    it "combines scopes" $ do
        let people = HasUserType agents person
            associations = HasUserType agents associationType
        member association agents alix (Or associations people) `shouldBe` True
        member association agents alix (And associations people) `shouldBe` False
        member association agents alix (Not associations) `shouldBe` True
    it "asks both sides of a combined scope to lie inside" $ do
        let people = HasUserType agents person
        contains association (Or (IsItem agents alix) (IsItem agents hillWalkers)) people `shouldBe` False
        contains association (Or (IsItem agents alix) people) (HasType agents) `shouldBe` True
    it "walks up from an item to the root of its type" $
        lineage association alix `shouldBe` [alix, person]
    it "ends on a type that is its own ancestor" $ do
        let looped = after [AddedAgentType (AgentType HType.AgentType person (Just volunteer))]
        lineage looped alix `shouldBe` [alix, person, volunteer]
        isAscendantOf looped alix associationType `shouldBe` False
        member looped agents alix (HasUserType agents volunteer) `shouldBe` True
