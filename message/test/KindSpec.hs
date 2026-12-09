{-# LANGUAGE OverloadedStrings #-}

module KindSpec (spec) where

import Arbitrary ()
import Data.Aeson (decode, encode)
import Data.Maybe (isNothing)
import Ident.Identifier (Identifier)
import Ident.IdentifierType (IdentifierType)
import Ident.Kinds (identifierKinds)
import Payload (Connection, Payload (..), PayloadKind, Role, allKinds, announced, factKinds, kindOf)
import Test.Hspec (Spec, describe, it, shouldBe, shouldSatisfy)
import Test.Hspec.QuickCheck (prop)
import Test.QuickCheck ((===))

spec :: Spec
spec = describe "Payload kinds" $ do
    prop "the kind of any payload is one of all kinds" $ \(p :: Payload) ->
        kindOf p `elem` allKinds
    prop "a kind survives a JSON round trip" $ \(k :: PayloadKind) ->
        decode (encode k) === Just k
    prop "a role survives a JSON round trip" $ \(r :: Role) ->
        decode (encode r) === Just r
    it "a string that names no payload is not a kind" $
        (decode "\"AddedNothing\"" :: Maybe PayloadKind) `shouldBe` Nothing
    prop "the handshake announces its connection" $ \(c :: Connection) ->
        announced (InitiatedConnection c) === Just c
    prop "every payload but the handshake is a fact" $ \(p :: Payload) ->
        (kindOf p `elem` factKinds) === isNothing (announced p)
    prop "an identifier is of an identifier kind" $ \(i :: Identifier) ->
        kindOf (AddedIdentifier i) `elem` identifierKinds
    prop "so are an identifier type added, changed or removed" $ \(t :: IdentifierType) ->
        all ((`elem` identifierKinds) . kindOf) [AddedIdentifierType t, ChangedIdentifierType t t, RemovedIdentifierType t]
    it "identifier kinds are some of the facts, not all of them" $ do
        identifierKinds `shouldSatisfy` all (`elem` factKinds)
        factKinds `shouldSatisfy` any (`notElem` identifierKinds)
