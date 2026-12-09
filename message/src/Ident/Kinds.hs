module Ident.Kinds (identifierKinds) where

import Data.Set (Set)
import Data.Set qualified as Set
import Data.UUID qualified as UUID
import Hierarchy.Type qualified as HType
import Ident.Identifier (Identifier (..))
import Ident.IdentifierType (IdentifierType (..))
import Payload (Payload (..), PayloadKind, kindOf)
import Scope (Scope (Empty))
import Type (Type (HType))

-- | The kinds that concern identifiers: the ones the @ident@ capability handles.
identifierKinds :: Set PayloadKind
identifierKinds =
    Set.fromList $
        kindOf
            <$> [ AddedIdentifierType identifierType
                , ChangedIdentifierType identifierType identifierType
                , RemovedIdentifierType identifierType
                , AddedIdentifier identifier
                ]
  where
    -- These values stand for their constructors: what they hold is never read.
    identifierType = IdentifierType mempty [] Empty False False
    identifier = Identifier (HType HType.AgentType) UUID.nil mempty []
