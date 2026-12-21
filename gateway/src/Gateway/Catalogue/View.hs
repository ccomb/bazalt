{-# LANGUAGE DerivingVia #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The operations that read: what falls due, what is fulfilled, what each
agent owns and holds, what two agents owe each other, and what a process cost
and brought in. Each that reads events or commitments can be asked as of a
past day, and each names what it
could not compute instead of counting it as zero.
-}
module Gateway.Catalogue.View (
    viewing,
) where

import Commitment.Commitment qualified as Commitment (Commitment (..))
import Configuration.Table (Counted (..))
import Contract.Contract qualified as Contract (Contract (..))
import Control.Monad (guard, unless, when)
import Data.Aeson (FromJSON, ToJSON)
import Data.Bifunctor (first)
import Data.Either (partitionEithers)
import Data.Foldable (for_, traverse_)
import Data.List (sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, isNothing)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Event.Event qualified as Event (Event (..))
import GHC.Generics (Generic)
import Gateway.Catalogue.Common (Ref (..), agentKind, commitmentKind, found, processKind, ref, resourceKind, resourceTypeKind, seenOn, shown, today, told, unprocessable)
import Gateway.Operation (About (..), Closed (..), Operation, Refusal (..), ToSchema, query)
import Group.Group (Group (..))
import Rea.Balance (Balance (..), Moved (..), Stocked (..), balances, inStock, movedOfEach, stockedBy, unitOf)
import Rea.Balance qualified as Balance (countedIn, unlisted)
import Rea.Calendar (dayOf)
import Rea.Due qualified as Due
import Rea.Eval (Figure (..), figuresOf)
import Rea.Exchange (FollowUp (..), assignedOf, followUps, links)
import Rea.Exchange qualified as Exchange
import Rea.Hierarchy (groupsOf, isAscendantOf)
import Rea.Position (Position (..), positions)
import Rea.Position qualified as Position (balance)
import Rea.Problem (Problem (NoFigure), describe)
import Rea.Process (Margin (..), Piece (..), Sold (..), Summary (..), summaries, summary, whyNoMargin)
import Rea.Schedule (Row (..), Schedule (..), about, contractOfRow, gatheredBy, schedule)
import Rea.Schedule qualified as Schedule (Origin (..), Progress (..), progress)
import Rea.Scope (kindOf)
import Rea.State (State (..))
import Rea.Statement (statement)
import Rea.Statement qualified as Statement (Account (..), open, remaining)
import Rea.Terms (Created (..), Instalment (term), Outcome (..), outcomes)
import Type (Type (TType))
import Typed.Type qualified as TType
import Value.Value (Value (..))

viewing :: [Operation State]
viewing = [scheduleView, termProgress, agentSchedule, statementView, followUpView, followUpsView, eventFollowUp, stock, movements, figures, unlisted, positionView, processSummary, processSummaries]

asOfHelp :: Text
asOfHelp = "\"as_of\" is a past day: the answer then leaves out the events that occurred after that day and the commitments agreed after it. A commitment agreed before and due later stays. Nothing else goes back in time: the rest of the journal is read as it is today, so a figure or a group corrected since then counts as corrected. "

-- ---------------------------------------------------------------------------
-- What falls due
-- ---------------------------------------------------------------------------

data AskSchedule = AskSchedule
    { agent :: Maybe UUID
    , group :: Maybe UUID
    , outside :: Maybe UUID
    , contract :: Maybe UUID
    , commitment :: Maybe UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskSchedule

-- | Where the due date of a row comes from.
data Why = ByTerm | OnItsDate | CreatedByTerm
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Why

data DueRow = DueRow
    { due :: Day
    , provider :: Ref
    , receiver :: Ref
    , resourceType :: Ref
    , amount :: Scientific
    , settled :: Scientific
    , left :: Scientific
    , commitment :: UUID
    , contract :: Maybe Ref
    , why :: Why
    , term :: Maybe UUID
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed DueRow

{- | What the rows of a group add up to between two agents, in one resource
type: an invoice asks for one total, where its lines give one row each.
-}
data DueTotal = DueTotal
    { provider :: Ref
    , receiver :: Ref
    , resourceType :: Ref
    , amount :: Scientific
    , settled :: Scientific
    , left :: Scientific
    , net :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed DueTotal

data DueRows = DueRows
    { rows :: [DueRow]
    , totals :: Maybe [DueTotal]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed DueRows

scheduleView :: Operation State
scheduleView =
    query
        About
            { name = "schedule"
            , title = "List what falls due, commitment by commitment"
            , description =
                "List every due date, oldest first: who owes how much of what to whom on which day, how much of it is already \"settled\" by events \
                \and how much is \"left\". A commitment split by payment terms gives one row per instalment; taxes and other commitments created by terms \
                \have their own rows. \"commitment\" is the identifier an event must fulfil to settle the row. \"why\" says where the due date comes from: \
                \\"by_term\" (a payment term, whose identifier is then under \"term\": a contract paid in two parts is followed part by part), \"on_its_date\" (the date entered with the commitment), \"created_by_term\" (a commitment a term created). \
                \\"contract\" names the contract the row comes from, when it has one: the fee of one year and the fee of the next are told apart by it. \
                \A row a term made carries the contract of what fired the term: a tax, the contract of the sale it is owed on. \
                \With \"agent\", only the rows this agent provides or receives. With \"contract\", only the rows of that contract. \
                \With \"commitment\", only the rows of that commitment, by the identifier a row gives: how much of one tax is settled and when it falls due. \
                \With \"group\", only the rows of what was put in that group, and of what terms made of it: an invoice is a group \
                \(add_group, with \"holds\": \"commitment\") in which put_in_group puts the two commitments of each of its lines, \
                \and the schedule of that group is what the invoice asks for, tax included, and what is left to pay on it. \
                \A row a term made follows what fired the term, so the invoice of one call on a volume holds that call alone, \
                \not the money owed for the whole volume, which the other calls share. \
                \A credit note put in the group of its invoice shows beside it. \
                \With \"group\", \"totals\" adds the rows up, all due dates together: one total for each provider, receiver and resource type, \
                \with its \"amount\", what is \"settled\" and \"left\", and \"net\", what is left less what the receiver still owes the provider \
                \in the same group: what is left to pay on an invoice once its credit note is taken off. \
                \With \"outside\", a group type, only the rows that no group of that type, or of one below it, is about: such a group holds neither what made the row, \
                \nor what that is exchanged for, nor, for a row no event made, an event that fulfils either: the instalment a delivery made due follows that delivery alone. When invoices are the groups of that type, this is what is due and not invoiced yet, \
                \whether an invoice holds the commitments of its lines or the deliveries it was read from. What is exchanged is the pair an exchange was agreed as: \
                \the money owed for a volume stays in the list whatever its calls, each of which has its own rows. \
                \\"group\" reads less: the schedule of an invoice that holds a delivery lists what terms made of it, not a price dated on its own. "
                    <> asOfHelp
                    <> "\"problems\" lists what could not be computed."
            }
        ( \_ now (i :: AskSchedule) -> do
            let s = seenOn i.asOf now
                book = schedule s
                concerns row = maybe True (\who -> row.provider == who || row.receiver == who) i.agent
                gathered row = maybe True (\group -> any (elem group . groupsOf s) (gatheredBy row)) i.group
                apart row = maybe True (\kind -> not (any (any (\g -> isAscendantOf s g.type_ kind) . (`Map.lookup` s.groups)) (concatMap (groupsOf s) (about s row)))) i.outside
                within row = maybe True ((== contractOfRow s row) . Just) i.contract
                itself row = maybe True (== row.commitment) i.commitment
            traverse_ (found "agent" s.agents) i.agent
            traverse_ (found "contract" s.contracts) i.contract
            traverse_ (found "group type" s.groupTypes) i.outside
            -- a commitment a term created is in no journal: it is known by what the terms make
            for_ i.commitment $ \c ->
                unless (Map.member c s.commitments || any ((== c) . (.commitment)) book.rows || any ((== c) . (.uuid)) (snd (outcomes s (links s))).created) $
                    Left (NotFound ("No commitment has the identifier " <> UUID.toText c <> ": a row of the schedule gives it."))
            for_ i.group $ \group -> do
                held <- kindOf . (.scope) <$> found "group" s.groups group
                unless (held `elem` [Just (TType TType.Commitment), Just (TType TType.Event)]) $
                    Left (InvalidInput "The schedule of a group is asked of a group that holds commitments or events: this one holds something else.")
            let kept = filter (\row -> concerns row && gathered row && apart row && within row && itself row) book.rows
            pure DueRows{rows = map (dueRow s) kept, totals = map (dueTotal s) (Due.totals kept) <$ i.group, problems = told book.problems}
        )

data AskTermProgress = AskTermProgress
    { contract :: UUID
    , resourceType :: UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskTermProgress

data TermRow = TermRow
    { term :: UUID
    , ratio :: Scientific
    , planned :: Scientific
    , made :: Scientific
    , toCome :: Scientific
    , due :: Scientific
    , settled :: Scientific
    , left :: Scientific
    , nextDue :: Maybe Day
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed TermRow

data TermRows = TermRows
    { terms :: [TermRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed TermRows

termProgress :: Operation State
termProgress =
    query
        About
            { name = "term_progress"
            , title = "Follow what each payment term of a contract has made due"
            , description =
                "For one \"contract\", one row per payment term that can apply to it (those of its contract type, of the types above and of the types that reach every exchange), \
                \\"term\" being its identifier: a contract paid 30 % on order and 70 % after shipment has two rows. \
                \\"resource_type\" is the currency the contract is paid in: name that one, the operation cannot tell a currency from goods. \
                \\"made\" is what the term has made due so far, before taxes. \"planned\" is what it was to make due: for a term fired when a commitment is agreed, what it made; \
                \for a term fired by an event, its share (\"ratio\") of everything the commitments of the contract promise in that resource type, a call counted in its volume, \
                \whoever owes it and whether or not such an event will ever come: a term nothing of this contract fires keeps all of it to come. \
                \\"to_come\" is planned less made, and nothing when more was made than planned; a cent of rounding can stay there. \
                \\"due\" is what its instalments ask for, with the taxes when the term counts its share on the price with additions, \
                \with what is \"settled\" and \"left\", and \"next_due\" the day of the oldest instalment not settled in full. \
                \\"problems\" lists what the schedule could not compute: an instalment missing for that reason reads as nothing made. "
                    <> asOfHelp
            }
        ( \_ now (i :: AskTermProgress) -> do
            let s = seenOn i.asOf now
            contract <- found "contract" s.contracts i.contract
            _ <- found "resource type" s.resourceTypes i.resourceType
            (problems, rows) <- first unprocessable (Schedule.progress s contract i.resourceType)
            pure . flip TermRows (told problems) $
                [ TermRow
                    { term = row.term
                    , ratio = shown row.ratio
                    , planned = shown row.planned
                    , made = shown row.made
                    , toCome = shown (max 0 (row.planned - row.made))
                    , due = shown row.due
                    , settled = shown row.paid
                    , left = shown (row.due - row.paid)
                    , nextDue = row.nextDue
                    }
                | row <- rows
                ]
        )

dueTotal :: State -> Due.Total -> DueTotal
dueTotal s total =
    DueTotal
        { provider = ref s agentKind total.provider
        , receiver = ref s agentKind total.receiver
        , resourceType = ref s resourceTypeKind total.resourceType
        , amount = shown total.amount
        , settled = shown total.settled
        , left = shown (total.amount - total.settled)
        , net = shown total.net
        }

dueRow :: State -> Row -> DueRow
dueRow s row =
    DueRow
        { due = row.due
        , provider = ref s agentKind row.provider
        , receiver = ref s agentKind row.receiver
        , resourceType = ref s resourceTypeKind row.resourceType
        , amount = shown row.amount
        , settled = shown row.settled
        , left = shown (row.amount - row.settled)
        , commitment = row.commitment
        , contract = ref s (TType TType.Contract) <$> contractOfRow s row
        , why = case row.origin of
            Schedule.ByTerm _ -> ByTerm
            Schedule.OnItsDate -> OnItsDate
            Schedule.CreatedBy _ _ -> CreatedByTerm
        , term = case row.origin of
            Schedule.ByTerm made -> Just made.term
            Schedule.OnItsDate -> Nothing
            Schedule.CreatedBy _ _ -> Nothing
        }

data AskAgentSchedule = AskAgentSchedule
    { agent :: UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskAgentSchedule

data Way = Provides | Receives
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Way

wayOf :: Due.Way -> Way
wayOf Due.Provides = Provides
wayOf Due.Receives = Receives

data DueLine = DueLine
    { due :: Day
    , resourceType :: Ref
    , way :: Way
    , amount :: Scientific
    , settled :: Scientific
    , left :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed DueLine

data DueLines = DueLines
    { lines :: [DueLine]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed DueLines

agentSchedule :: Operation State
agentSchedule =
    query
        About
            { name = "agent_schedule"
            , title = "Total what falls due for one agent, per day and per resource type"
            , description =
                "The schedule as one agent sees it: for each day and each resource type (each currency, each good), what the agent \"provides\" (pays, delivers) \
                \and what it \"receives\", added up, with how much is already \"settled\" and how much is \"left\". This is the treasury forecast of the agent \
                \when read on its currencies. "
                    <> asOfHelp
                    <> "\"problems\" lists what could not be computed."
            }
        ( \_ now (i :: AskAgentSchedule) -> do
            let s = seenOn i.asOf now
                book = schedule s
                line l =
                    DueLine
                        { due = l.due
                        , resourceType = ref s resourceTypeKind l.resourceType
                        , way = wayOf l.way
                        , amount = shown l.amount
                        , settled = shown l.settled
                        , left = shown (l.amount - l.settled)
                        }
            _ <- found "agent" s.agents i.agent
            pure DueLines{lines = map line (Due.seenBy i.agent book.rows), problems = told book.problems}
        )

data AskStatement = AskStatement
    { agent :: UUID
    , asOf :: Maybe Day
    , openOnly :: Maybe Bool
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskStatement

data AccountLine = AccountLine
    { partner :: Ref
    , resourceType :: Ref
    , way :: Way
    , promised :: Scientific
    , settled :: Scientific
    , left :: Scientific
    , unpromised :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed AccountLine

data Accounts = Accounts
    { accounts :: [AccountLine]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Accounts

statementView :: Operation State
statementView =
    query
        About
            { name = "statement"
            , title = "Total what an agent and each other agent owe each other"
            , description =
                "The schedule added up per partner: for each other agent (\"partner\") and each resource type (each currency, each good), what the agent \"provides\" \
                \to it or \"receives\" from it. \"promised\" adds up every due date between the two, taxes and other commitments created by terms included, \
                \\"settled\" what events already fulfilled of it, and \"left\" the rest. \"unpromised\" is what was handed over that way and answers no promise: \
                \a payment in excess, whether it was assigned to nothing or to a promise that has since become smaller, a delivery nobody ordered. This is the balance of each customer, each supplier or each member in one answer: \
                \what a member owes of its fee, has paid towards it, has left to pay and has paid in excess. \
                \With \"open_only\": true, only the lines with something \"left\" or \"unpromised\" are given: who still owes and who paid too much, \
                \which is what to ask when the agent has many partners. "
                    <> asOfHelp
                    <> "\"problems\" lists what could not be computed."
            }
        ( \_ now (i :: AskStatement) -> do
            let s = seenOn i.asOf now
                (problems, accounts) = statement s i.agent
                line a =
                    AccountLine
                        { partner = ref s agentKind a.partner
                        , resourceType = ref s resourceTypeKind a.resourceType
                        , way = wayOf a.way
                        , promised = shown a.promised
                        , settled = shown a.settled
                        , left = shown (Statement.remaining a)
                        , unpromised = shown a.unpromised
                        }
            _ <- found "agent" s.agents i.agent
            pure Accounts{accounts = map line (filter (\a -> i.openOnly /= Just True || Statement.open a) accounts), problems = told problems}
        )

-- ---------------------------------------------------------------------------
-- What is fulfilled
-- ---------------------------------------------------------------------------

data AskFollowUp = AskFollowUp
    { commitment :: UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskFollowUp

data Followed = Followed
    { promised :: Scientific
    , called :: Scientific
    , fulfilled :: Scientific
    , leftToCall :: Scientific
    , leftToFulfil :: Scientific
    , calledShare :: Maybe Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Followed

-- | Why a commitment a term creates has no follow-up: nothing is made within it, and the schedule already follows it.
createdByTerm :: Refusal
createdByTerm = Unprocessable "A term created this commitment, a tax for example: follow_up reads only the commitments that were entered. Ask schedule with this \"commitment\": its row says when it falls due, how much of it is settled and how much is left."

followUpView :: Operation State
followUpView =
    query
        About
            { name = "follow_up"
            , title = "Follow how far a commitment is called and fulfilled"
            , description =
                "For one commitment entered in the journal (one a term created is followed by its row of the schedule): how much was \"promised\", how much of it was \"called\" by commitments made within it (the calls on a volume), \
                \how much is \"fulfilled\" by events (on the commitment itself or on its calls), and what is left of each. \"called_share\" is called over promised \
                \(0.8 when 80 % of a volume has been called): compare it with the threshold at which a warning is wanted. It is absent when nothing is promised. "
                    <> asOfHelp
            }
        ( \_ now (i :: AskFollowUp) -> do
            let s = seenOn i.asOf now
            when (any ((== i.commitment) . (.uuid)) (snd (outcomes s (links s))).created) (Left createdByTerm)
            known <- found "commitment" s.commitments i.commitment
            followed <$> first unprocessable (Exchange.followUp s (links s) known)
        )

followed :: FollowUp -> Followed
followed follow =
    Followed
        { promised = shown follow.promise
        , called = shown follow.called
        , fulfilled = shown follow.fulfilled
        , leftToCall = shown (Exchange.leftToCall follow)
        , leftToFulfil = shown (Exchange.leftToFulfil follow)
        , calledShare = shown (follow.called / follow.promise) <$ guard (follow.promise /= 0)
        }

data AskFollowUps = AskFollowUps
    { agent :: Maybe UUID
    , contract :: Maybe UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskFollowUps

data FollowedRow = FollowedRow
    { commitment :: UUID
    , contract :: Maybe Ref
    , due :: Day
    , provider :: Ref
    , receiver :: Ref
    , resource :: Maybe Ref
    , resourceType :: Ref
    , followUp :: Followed
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed FollowedRow

data FollowedRows = FollowedRows
    { rows :: [FollowedRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed FollowedRows

followUpsView :: Operation State
followUpsView =
    query
        About
            { name = "follow_ups"
            , title = "Follow every commitment of a contract or of an agent"
            , description =
                "One row per commitment entered on its own: who provides, who receives, what, the day it is \"due\", the \"contract\" it is a clause of, \
                \and under \"follow_up\" what follow_up gives for it: how much is promised, called, fulfilled and left. \
                \A call made within a volume has no row: it is counted in the row of its volume. A commitment a term created (a tax) has none either: \
                \the schedule follows it. \"agent\" keeps what that agent provides or receives, \"contract\" the clauses of that contract; \
                \a volume is kept as well when one of its calls is. "
                    <> asOfHelp
                    <> "A commitment that cannot be followed has no row: \"problems\" names it and says what is missing."
            }
        ( \_ now (i :: AskFollowUps) -> do
            let s = seenOn i.asOf now
            traverse_ (found "agent" s.agents) i.agent
            traverse_ (found "contract" s.contracts) i.contract
            (failed, rows) <- first unprocessable (followUps s i.agent i.contract)
            pure
                FollowedRows
                    { rows =
                        [ FollowedRow
                            { commitment = c.uuid
                            , contract = ref s (TType TType.Contract) . (.uuid) <$> contract
                            , due = dayOf c.when
                            , provider = ref s agentKind c.provider
                            , receiver = ref s agentKind c.receiver
                            , resource = lotOf s (stockedBy c.flow)
                            , resourceType = ref s resourceTypeKind (unitOf (stockedBy c.flow))
                            , followUp = followed follow
                            }
                        | (c, contract, follow) <- rows
                        ]
                    , problems = [(ref s commitmentKind c.uuid).name <> ": " <> describe problem | (c, problem) <- failed]
                    }
        )

data AskAssigned = AskAssigned
    { event :: UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskAssigned

data Assigned = Assigned
    { moved :: Scientific
    , assigned :: Scientific
    , unassigned :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed Assigned

eventFollowUp :: Operation State
eventFollowUp =
    query
        About
            { name = "event_follow_up"
            , title = "Follow how much of an event answers promises"
            , description =
                "For one event: how much it \"moved\", how much of that is \"assigned\" to the commitments it fulfils, and what is left \"unassigned\". \
                \A payment of 200 that fulfils a fee of 180 leaves 20 unassigned: paid in excess, or in advance of a promise not yet made. "
                    <> asOfHelp
            }
        ( \_ now (i :: AskAssigned) -> do
            let s = seenOn i.asOf now
            known <- found "event" s.events i.event
            whole <- first unprocessable (Exchange.moved s known)
            let answered = assignedOf (links s) known
            pure Assigned{moved = shown whole, assigned = shown answered, unassigned = shown (whole - answered)}
        )

-- ---------------------------------------------------------------------------
-- What is owned and held
-- ---------------------------------------------------------------------------

data AskStock = AskStock
    { agent :: Maybe UUID
    , countedIn :: Maybe UUID
    , roundUp :: Maybe Bool
    , emptied :: Maybe Bool
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskStock

data StockRow = StockRow
    { agent :: Ref
    , resource :: Maybe Ref
    , resourceType :: Ref
    , countedIn :: Ref
    , owns :: Scientific
    , holds :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed StockRow

data StockRows = StockRows
    { rows :: [StockRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed StockRows

stock :: Operation State
stock =
    query
        About
            { name = "stock"
            , title = "List what each agent owns and what it holds"
            , description =
                "For each agent and each thing counted: what the agent \"owns\" (the rights it received minus those it handed over) and what it \"holds\" \
                \(the things that came into its hands minus those that left). Goods in a warehouse are owned by one agent and held by another. \
                \A resource followed on its own, such as a lot, has its own row with \"resource\"; what is only counted has a row per resource type. \
                \Money shows the same way: what an agent received minus what it paid. \
                \A service received shows as owned too, since no fact says it was used up. Rows where both figures are zero are left out, unless \"emptied\" is true: \
                \whatever an event moved to or from the agent then keeps its row at zero, a lot as a resource type or money, where what no event ever moved for it has no row. \
                \A row at zero says the agent had some and has none left, not why: a lot sold out, handed on by a carrier, or sent back. No row says nothing came to this agent, not that something is on its way. \
                \With \"agent\", only the rows of that agent. With \"counted_in\", the figures are converted into that resource type through the equivalences \
                \of the day (kilos into pallets); \"round_up\" then counts a started unit as a whole one, below zero as above, and is refused without \"counted_in\". A row that cannot be converted is reported in \"problems\" \
                \and left out, never shown as zero. "
                    <> asOfHelp
            }
        ( \context now (i :: AskStock) -> do
            let s = seenOn i.asOf now
                day = fromMaybe (today context) i.asOf
                (uncounted, held) = balances s
                wanted ((who, _), balance) = maybe True (== who) i.agent && (i.emptied == Just True || inStock balance)
                row ((who, what), balance) = do
                    counted <- maybe (Right balance) (\unit -> Balance.countedIn s day (Counted unit (i.roundUp == Just True)) what balance) i.countedIn
                    pure
                        StockRow
                            { agent = ref s agentKind who
                            , resource = lotOf s what
                            , resourceType = ref s resourceTypeKind (unitOf what)
                            , countedIn = ref s resourceTypeKind (fromMaybe (unitOf what) i.countedIn)
                            , owns = shown counted.rights
                            , holds = shown counted.control
                            }
                (unconverted, rows) = partitionEithers (map row (filter wanted (Map.toList held)))
            traverse_ (found "agent" s.agents) i.agent
            when (i.roundUp == Just True && isNothing i.countedIn) $ Left (InvalidInput "\"round_up\" rounds what \"counted_in\" converts: give \"counted_in\" too, or leave \"round_up\" out.")
            pure StockRows{rows, problems = told (uncounted <> unconverted)}
        )

-- | The resource of what is stocked, when it is one followed on its own.
lotOf :: State -> Stocked -> Maybe Ref
lotOf s what = case what of
    Lot resource _ -> Just (ref s resourceKind resource)
    Kind _ -> Nothing

-- ---------------------------------------------------------------------------
-- What was received and handed over
-- ---------------------------------------------------------------------------

data AskMovements = AskMovements
    { agent :: UUID
    , from :: Day
    , through :: Day
    , byLot :: Maybe Bool
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskMovements

data MovementRow = MovementRow
    { resource :: Maybe Ref
    , resourceType :: Ref
    , received :: Scientific
    , provided :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed MovementRow

data MovementRows = MovementRows
    { rows :: [MovementRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed MovementRows

movements :: Operation State
movements =
    query
        About
            { name = "movements"
            , title = "Total what an agent received and handed over between two days"
            , description =
                "For one \"agent\" and each resource type: what it \"received\" and what it \"provided\" from the day \"from\" through the day \"through\", \
                \both included, each added up on its own: the money received in a month, the money paid in a year, the kilos that came in and those that went out. \
                \stock gives only the difference between the two since the beginning: an association that received 440 € of fees and paid 90 € of rent \
                \owns 350 € more, and this view says 440 received and 90 provided. \
                \Only the events that hand rights over are counted, not those that move goods from one keeper to another, and the lots of one resource type \
                \are added up together, unless \"by_lot\" is true: a resource followed on its own then has its own row, with \"resource\": what came in of one lot and what went out of it. \
                \A row without \"resource\" is then only what moved with no lot named, not the total of its resource type, and a lot entered again under another type has a row per type. An event that hands rights back (a credit note, goods returned) counts as provided by the one who hands back \
                \and received by the other: it is not taken off what was received before, so what was sold once returns are taken off is read in process_summary, not here. An event that cannot be counted is reported in \"problems\"."
            }
        ( \_ s (i :: AskMovements) -> do
            traverse_ (found "agent" s.agents) [i.agent]
            when (i.through < i.from) $ Left (InvalidInput "\"through\" is a day before \"from\": give the first day, then the last.")
            let (uncounted, moved) = movedOfEach s i.from i.through
                apart what = if i.byLot == Just True then what else Kind (unitOf what)
            pure
                MovementRows
                    { rows = [MovementRow{resource = lotOf s what, resourceType = ref s resourceTypeKind (unitOf what), received = shown m.received, provided = shown m.provided} | ((who, what), m) <- Map.toList (Map.mapKeysWith (<>) (fmap apart) moved), who == i.agent]
                    , problems = told uncounted
                    }
        )

-- ---------------------------------------------------------------------------
-- The figures of an item
-- ---------------------------------------------------------------------------

newtype AskFigures = AskFigures
    { item :: UUID
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskFigures

data FigureRow = FigureRow
    { name :: Text
    , value :: Maybe Scientific
    , day :: Maybe Day
    , daysLeft :: Maybe Integer
    , since :: Maybe Day
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed FigureRow

data FigureRows = FigureRows
    { rows :: [FigureRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed FigureRows

figures :: Operation State
figures =
    query
        About
            { name = "figures"
            , title = "Read the figures of an item, each with the day it holds from"
            , description =
                "What set_figure gave one \"item\": each figure by its \"name\", its \"value\" and the day it holds from in \"since\", \
                \which is absent when it holds from the beginning. A figure set from several days has a row per day, oldest first: \
                \the index of a step before and after 1 January. A figure that is a day, the best-before day of a lot, has no \"value\": \
                \its row gives the \"day\" and \"days_left\", the days from today to that day, below zero once it is past. \
                \The figures are those of today: no past day is asked, since a figure corrected is read as corrected. \
                \A figure that cannot be computed is reported in \"problems\"."
            }
        ( \context s (i :: AskFigures) -> do
            traverse_ (found "item" s.index) [i.item]
            let row (v, worth) = said v <$> first (NoFigure v.name i.item) worth
                said v worth = FigureRow{name = v.name, value = amount, day = onDay, daysLeft = left, since = if v.since == 0 then Nothing else Just (dayOf v.since)}
                  where
                    (amount, onDay, left) = case worth of
                        Amount w -> (Just (shown w), Nothing, Nothing)
                        OnDay on days -> (Nothing, Just on, Just days)
                (unread, set) = partitionEithers (map row (figuresOf s (today context) i.item))
            pure FigureRows{rows = set, problems = told unread}
        )

-- ---------------------------------------------------------------------------
-- What an agent received that no group lists
-- ---------------------------------------------------------------------------

data AskUnlisted = AskUnlisted
    { agent :: UUID
    , listedBy :: UUID
    , resourceType :: Maybe UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskUnlisted

data UnlistedRow = UnlistedRow
    { event :: UUID
    , on :: Day
    , provider :: Ref
    , resource :: Maybe Ref
    , resourceType :: Ref
    , quantity :: Maybe Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed UnlistedRow

data UnlistedRows = UnlistedRows
    { rows :: [UnlistedRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed UnlistedRows

unlisted :: Operation State
unlisted =
    query
        About
            { name = "unlisted"
            , title = "List what an agent received from a provider no group lists for it"
            , description =
                "A rule a business gives itself, such as buying an article only from a supplier approved for it, is said with groups: \
                \one group per approval, of a group type of its own that lets an item be in several groups, holding the supplier and the article \
                \it is approved for (put_in_group, with \"since\" for the day the approval starts, take_out_of_group for the day it ends). \
                \This view lists, for one \"agent\", each event that handed it rights over something, when no group of the group type \"listed_by\", \
                \or of a type below, names both its provider and what it moved on the day of the event. \
                \A group names an item itself, or its type or a type above: an approval for a resource type holds for its lots and for the types below, \
                \one for an agent type for every agent of that type, and one for a single lot for that lot alone. \
                \A group always names both sides: a supplier approved for everything is in a group with the resource type above all it sells, \
                \and the stock a journal opens with is covered the same way. \
                \\"resource_type\" keeps the events of that resource type and of those below: the goods, without the services and the money. \
                \Nothing is refused: an event listed here is in the journal and counts, the view only says no approval covers it. \
                \An article that no group names, itself or by a type above, is listed with every event that moved it. \
                \An event that hands rights back (a credit note) is not looked at. \
                \A lot is read under the resource type the event moved it under. An event whose type cannot be read is reported in \"problems\"; \
                \one whose quantity cannot be read stays listed without \"quantity\", with the reason in \"problems\". "
                    <> asOfHelp
            }
        ( \_ now (i :: AskUnlisted) -> do
            let s = seenOn i.asOf now
            traverse_ (found "agent" s.agents) [i.agent]
            traverse_ (found "group type" s.groupTypes) [i.listedBy]
            traverse_ (found "resource type" s.resourceTypes) i.resourceType
            let (unread, listed) = Balance.unlisted s i.listedBy i.agent
                -- the quantity is only shown: an event whose quantity cannot be read stays listed
                kept = [(e, what, Exchange.moved s e) | (e, what) <- listed, maybe True (isAscendantOf s (unitOf what)) i.resourceType]
                row (e, what, quantity) = UnlistedRow{event = e.uuid, on = dayOf e.when, provider = ref s agentKind e.provider, resource = lotOf s what, resourceType = ref s resourceTypeKind (unitOf what), quantity = either (const Nothing) (Just . shown) quantity}
            pure UnlistedRows{rows = sortOn (.on) (map row kept), problems = told (unread <> [problem | (_, _, Left problem) <- kept])}
        )

-- ---------------------------------------------------------------------------
-- What two agents owe each other
-- ---------------------------------------------------------------------------

data AskPosition = AskPosition
    { agent :: UUID
    , towards :: UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskPosition

data PositionRow = PositionRow
    { month :: Text
    , resourceType :: Ref
    , owes :: Scientific
    , isOwed :: Scientific
    , balance :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed PositionRow

data PositionRows = PositionRows
    { rows :: [PositionRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed PositionRows

positionView :: Operation State
positionView =
    query
        About
            { name = "position"
            , title = "Total what terms make an agent owe another, month by month"
            , description =
                "For the commitments that terms created between \"agent\" and the agent \"towards\" (a State for its taxes): per month in which they arose \
                \and per resource type, what the agent \"owes\", what it \"is_owed\", and the \"balance\" (is owed minus owes: negative when the agent has to pay). \
                \For a tax this is the tax due, the tax recoverable and the position of the month. \
                \A commitment arises on the day of what fired its term: the day of the event for a term fired when fulfilled, the day of the agreement \
                \for one fired when committed. The day it falls due plays no part. "
                    <> asOfHelp
                    <> "\"problems\" lists what could not be computed."
            }
        ( \_ now (i :: AskPosition) ->
            let s = seenOn i.asOf now
                (unknown, held) = positions s i.agent i.towards
                row ((month, resourceType), position) =
                    PositionRow
                        { month = T.pack (show month)
                        , resourceType = ref s resourceTypeKind resourceType
                        , owes = shown position.owes
                        , isOwed = shown position.isOwed
                        , balance = shown (Position.balance position)
                        }
             in Right PositionRows{rows = map row (Map.toList held), problems = told unknown}
        )

-- ---------------------------------------------------------------------------
-- What a process cost and brought in
-- ---------------------------------------------------------------------------

data AskProcess = AskProcess
    { process :: UUID
    , agent :: UUID
    , valuedIn :: UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskProcess

data PieceRow = PieceRow
    { event :: UUID
    , on :: Day
    , resource :: Maybe Ref
    , resourceType :: Ref
    , quantity :: Scientific
    , value :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed PieceRow

data MarginRow = MarginRow
    { resource :: Maybe Ref
    , resourceType :: Ref
    , bought :: Scientific
    , unitCost :: Scientific
    , soldQuantity :: Scientific
    , costOfSold :: Scientific
    , margin :: Scientific
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed MarginRow

data ProcessSummary = ProcessSummary
    { received :: [PieceRow]
    , givenBack :: [PieceRow]
    , provided :: [PieceRow]
    , takenBack :: [PieceRow]
    , cost :: Scientific
    , revenue :: Scientific
    , margin :: Maybe MarginRow
    , noMargin :: Maybe Text
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed ProcessSummary

processSummary :: Operation State
processSummary =
    query
        About
            { name = "process_summary"
            , title = "Sum up what a process cost and brought in"
            , description =
                "For one process (a deal, a project) seen by one \"agent\": the parts of events the agent \"received\" through it (purchases, and the shares \
                \of costs split by allocate_cost) and those it \"provided\" (sales), each with its value. Events whose type hands rights back are apart: \
                \\"given_back\" is what the agent handed back (goods returned to a supplier, what a credit note received takes off) and \"taken_back\" \
                \what was handed back to it (goods a customer returned, what a credit note given takes off). The \"cost\" is what was received less what \
                \was given back, the \"revenue\" what was provided less what was taken back. \
                \The quantity of a share of a cost is the part of the event given to this process (0.9 of a freight). \
                \Every value is converted into the resource type \"valued_in\" (a currency) at the rate of the day of its event. \
                \When one thing was bought and sold, \"margin\" gives the quantity bought, the cost per unit, the quantity sold, the cost of what was sold \
                \and the margin; otherwise \"no_margin\" says why there is none. "
                    <> asOfHelp
                    <> "A value that cannot be computed (an event that fulfils nothing, a missing rate) refuses the whole answer and names what is missing."
            }
        ( \_ now (i :: AskProcess) -> do
            let s = seenOn i.asOf now
            total <- first unprocessable (summary s i.agent i.valuedIn i.process)
            let (margin, noMargin) = soldAs s total.sold
            pure ProcessSummary{received = map (piece s) total.received, givenBack = map (piece s) total.givenBack, provided = map (piece s) total.provided, takenBack = map (piece s) total.takenBack, cost = shown total.cost, revenue = shown total.revenue, margin, noMargin}
        )

-- | The margin of what a process sold, or why it has none.
soldAs :: State -> Sold -> (Maybe MarginRow, Maybe Text)
soldAs s sold = (margin, whyNoMargin sold)
  where
    margin = case sold of
        Sold m ->
            Just
                MarginRow
                    { resource = lotOf s m.stocked
                    , resourceType = ref s resourceTypeKind (unitOf m.stocked)
                    , bought = shown m.bought
                    , unitCost = shown m.unitCost
                    , soldQuantity = shown m.quantity
                    , costOfSold = shown m.costOfSold
                    , margin = shown m.margin
                    }
        NothingProvided -> Nothing
        SeveralProvided _ -> Nothing
        NeverReceived _ -> Nothing
        OtherLotsReceived _ -> Nothing

data AskProcesses = AskProcesses
    { agent :: UUID
    , valuedIn :: UUID
    , type_ :: Maybe UUID
    , asOf :: Maybe Day
    }
    deriving stock (Generic)
    deriving (FromJSON, ToSchema) via Closed AskProcesses

data ProcessRow = ProcessRow
    { process :: Ref
    , cost :: Scientific
    , revenue :: Scientific
    , margin :: Maybe MarginRow
    , noMargin :: Maybe Text
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed ProcessRow

data ProcessRows = ProcessRows
    { rows :: [ProcessRow]
    , problems :: [Text]
    }
    deriving stock (Generic)
    deriving (ToJSON, ToSchema) via Closed ProcessRows

processSummaries :: Operation State
processSummaries =
    query
        About
            { name = "process_summaries"
            , title = "Sum up every process an agent took part in"
            , description =
                "One row per process (a deal, a project) through which the \"agent\" received or provided something: its \"cost\", its \"revenue\", \
                \and its \"margin\" or \"no_margin\", as process_summary gives them for one process, valued in the resource type \"valued_in\" (a currency). \
                \\"type\" keeps the processes of one process type and of the types below it. "
                    <> asOfHelp
                    <> "A process that cannot be summed up (an event that fulfils nothing, a missing rate) has no row: \"problems\" names it and says what is missing. \
                       \Ask process_summary for the events behind one row."
            }
        ( \_ now (i :: AskProcesses) -> do
            let s = seenOn i.asOf now
                named = ref s processKind
            (failed, summed) <- first unprocessable (summaries s i.agent i.valuedIn i.type_)
            pure
                ProcessRows
                    { rows = [ProcessRow{process = named p, cost = shown x.cost, revenue = shown x.revenue, margin, noMargin} | (p, x) <- summed, let (margin, noMargin) = soldAs s x.sold]
                    , problems = [(named p).name <> ": " <> describe problem | (p, problem) <- failed]
                    }
        )

piece :: State -> Piece -> PieceRow
piece s p =
    PieceRow
        { event = p.event
        , on = p.on
        , resource = lotOf s p.stocked
        , resourceType = ref s resourceTypeKind (unitOf p.stocked)
        , quantity = shown p.quantity
        , value = shown p.value
        }
