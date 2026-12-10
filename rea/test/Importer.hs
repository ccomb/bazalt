{-# LANGUAGE DisambiguateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The invented fruit importer of @docs/cases/fruit-importer.md@, written
as a journal: same names, same dates, same figures.
-}
module Importer where

import Agent.Agent (Agent (Agent))
import AgentType.AgentType (AgentType (AgentType))
import Association (processed)
import Commitment.Commitment (Commitment (..))
import Commitment.Fulfilment (Fulfilment (Fulfilment))
import CommitmentType.CommitmentType (CommitmentType (CommitmentType))
import Contract.Contract (Contract (Contract))
import ContractType.ContractType (ContractType (ContractType))
import ContractType.Term (Amount (..), Base (..), Creation (..), DueStep (..), Effect (..), Party (..), Reach (..), Share (..), Term (..), Trigger (..))
import Data.Ratio ((%))
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day, fromGregorian)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.UUID (UUID)
import Data.UUID qualified as UUID
import Data.Word (Word32)
import Event.Event (Event (..))
import EventType.EventType (EventType (..), Transfer (..))
import Expression (Expression (..))
import Expression.Observable (Observable (..))
import Flow (Flow (..))
import Hierarchy.Type qualified as HType
import Payload (Payload (..))
import Process.Process (Process (Process))
import Process.Reconcile (Reconciliation (Reconciliation))
import ProcessType.ProcessType (ProcessType (ProcessType))
import Rea.Calendar (startOf)
import Rea.State (State, replay)
import Resource.Resource (Resource (Resource))
import ResourceType.Equivalence (Equivalence (Equivalence))
import ResourceType.ResourceType (ResourceType (ResourceType))
import Scope (Scope (..))
import Type (Type (..))
import Typed.Type qualified as TType

nth :: Word32 -> UUID
nth = UUID.fromWords 0 0 0

-- | A day of 2026, the year of the case.
day :: Int -> Int -> Day
day = fromGregorian 2026

instant :: Int -> Int -> POSIXTime
instant month = startOf . day month

agents, commitments, events :: Type
agents = TType TType.Agent
commitments = TType TType.Commitment
events = TType TType.Event

-- Who.
company, stateType, soleil, ratna, verger, givre, ocean, quai, france, glaces, jura, switzerland :: UUID
company = nth 1
stateType = nth 2
soleil = nth 10
ratna = nth 11
verger = nth 12
givre = nth 13
ocean = nth 14
quai = nth 15
france = nth 16
glaces = nth 17
jura = nth 18
switzerland = nth 19

-- What is counted, and the two lots.
euro, dollar, alphonso, kesar, apricot, pallet, seaFreight, storage, insurance, kilo, lotA, lotK, franc, roadFreight :: UUID
euro = nth 20
dollar = nth 21
alphonso = nth 22
kesar = nth 23
apricot = nth 24
pallet = nth 25
seaFreight = nth 26
storage = nth 27
insurance = nth 28
kilo = nth 29
lotA = nth 30
lotK = nth 31
franc = nth 32
roadFreight = nth 33

{- Event types. An event hands over rights, or the goods themselves. The
kinds of hand-over of rights are told apart because terms fire on them: a tax
law does not treat a sale of food in France like a service, nor like food
delivered in Switzerland.
-}
rightsHandOver, goodsBoughtAbroad, foodSoldInFrance, serviceInFrance, goodsBoughtInUnion, freightCarried, payment, goodsHandOver, foodDeliveredInSwitzerland, serviceInSwitzerland, foodReturnedInFrance, serviceCreditedInFrance :: UUID
rightsHandOver = nth 40
goodsBoughtAbroad = nth 41
foodSoldInFrance = nth 42
serviceInFrance = nth 43
goodsBoughtInUnion = nth 44
freightCarried = nth 45
payment = nth 46
goodsHandOver = nth 47
foodDeliveredInSwitzerland = nth 48
serviceInSwitzerland = nth 49
foodReturnedInFrance = nth 38
serviceCreditedInFrance = nth 39

goodsOrder, moneyOwed, volume, call, serviceOrder, taxOwed :: UUID
goodsOrder = nth 50
moneyOwed = nth 51
volume = nth 52
call = nth 53
serviceOrder = nth 54
taxOwed = nth 55

-- Contract types carry the terms; a tax law reaches every exchange.
purchaseTerms, saleTerms, plainTerms, frenchTaxLaw, swissTaxLaw :: UUID
purchaseTerms = nth 60
saleTerms = nth 61
plainTerms = nth 62
frenchTaxLaw = nth 63
swissTaxLaw = nth 64

purchaseContract, saleContract, freightContract, storageContract, apricotContract, glacesContract, carriageContract :: UUID
purchaseContract = nth 70
saleContract = nth 71
freightContract = nth 72
storageContract = nth 73
apricotContract = nth 74
glacesContract = nth 75
carriageContract = nth 76

deal, d1, d2 :: UUID
deal = nth 80
d1 = nth 81
d2 = nth 82

-- Commitments.
orderA, owedA, orderK, owedK, freightOrder, freightOwed, givreVolume, givreOwes, call1, call2, apricotOrder, apricotOwed, glacesOrder, glacesOwes, carriageOrder, carriageOwed :: UUID
orderA = nth 100
owedA = nth 101
orderK = nth 102
owedK = nth 103
freightOrder = nth 104
freightOwed = nth 105
givreVolume = nth 106
givreOwes = nth 107
call1 = nth 108
call2 = nth 109
apricotOrder = nth 130
apricotOwed = nth 131
glacesOrder = nth 132
glacesOwes = nth 133
carriageOrder = nth 134
carriageOwed = nth 135

-- Events.
shipA, shipK, loadA, loadK, pay1, pay2, freightDone, payFreight, arriveA, arriveK, sale1, out1, sale2, out2, payGivre, apricotIn, apricotOut, carriageDone :: UUID
shipA = nth 200
shipK = nth 201
loadA = nth 202
loadK = nth 203
pay1 = nth 204
pay2 = nth 205
freightDone = nth 206
payFreight = nth 207
arriveA = nth 208
arriveK = nth 209
sale1 = nth 210
out1 = nth 211
sale2 = nth 212
out2 = nth 213
payGivre = nth 214
apricotIn = nth 230
apricotOut = nth 231
carriageDone = nth 232

cent :: Rational
cent = 1 % 100

quantity :: Text -> Expression
quantity = Leaf . Constant

-- | A flow counted in a resource type.
of_ :: UUID -> Flow
of_ u = ResourceTypeFlow (ResourceType HType.ResourceType u Nothing)

-- | A flow of one of the two lots.
lot :: UUID -> Flow
lot u
    | u == lotA = ResourceFlow (Resource TType.Resource lotA alphonso 18000)
    | otherwise = ResourceFlow (Resource TType.Resource lotK kesar 2000)

-- | A commitment from a provider to a receiver, agreed on a day and due on another.
promise :: UUID -> UUID -> (UUID, UUID) -> Text -> Flow -> (POSIXTime, POSIXTime) -> Commitment
promise u kind (provider, receiver) howMuch flow (agreed, due) =
    Commitment
        { what = TType.Commitment
        , uuid = u
        , when = due
        , agreed
        , qty = quantity howMuch
        , type_ = kind
        , provider
        , receiver
        , flow
        , contract = Nothing
        , inReturnFor = Nothing
        , within = Nothing
        }

-- | A pair: what is promised, and the money promised in return for it.
exchange :: UUID -> Commitment -> Commitment -> [Payload]
exchange agreement given back =
    [ AddedCommitment given{contract = Just agreement}
    , AddedCommitment back{contract = Just agreement, inReturnFor = Just given.uuid}
    ]

happened :: UUID -> UUID -> (UUID, UUID) -> Text -> Flow -> POSIXTime -> Payload
happened u kind (provider, receiver) howMuch flow when =
    AddedEvent Event{what = TType.Event, uuid = u, when, qty = quantity howMuch, type_ = kind, provider, receiver, flow}

fulfils :: UUID -> UUID -> Rational -> Payload
fulfils e c howMuch = Fulfilled (Fulfilment e c howMuch)

eventType :: UUID -> Maybe UUID -> Transfer -> Payload
eventType u parent transfers =
    AddedEventType
        EventType
            { what = HType.EventType
            , uuid = u
            , parent
            , providers = HasType agents
            , receivers = HasType agents
            , resources = Anything
            , createResource = False
            , qty = quantity "1"
            , transfers
            }

term :: Word32 -> Trigger -> Effect -> Term
term n trigger effect = Term{uuid = nth n, trigger, since = 0, ended = Nothing, effect}

part :: Rational -> Base -> [DueStep] -> Amount
part ratio base due = Amount{share = Share ratio cent, base, due}

{- | A State that collects a tax, and the resource type it is owed in when
that is not the one of the price.
-}
data Collector = Collector
    { state :: UUID
    , owedIn :: Maybe UUID
    }

-- | A tax owed to a State, or by it, at the end of the month plus twenty days.
tax :: Collector -> Rational -> Party -> Party -> Effect
tax to rate provider receiver =
    Creates Creation{type_ = taxOwed, provider, receiver, amount = part rate BeforeAdditions [EndOfMonth, AddDays 20], expressedIn = to.owedIn, among = Anything}

{- | A tax invoiced with what is sold: it adds to the price, the seller owes
it to the State and the State owes it to the buyer.
-}
invoiced :: Collector -> Word32 -> UUID -> Rational -> [Term]
invoiced to n kind rate =
    [ term n sold (AddsToPrice (Share rate cent))
    , term (n + 1) sold (tax to rate TriggerProvider (Named to.state))
    , term (n + 2) sold (tax to rate (Named to.state) TriggerReceiver)
    ]
  where
    sold = WhenFulfilled (HasUserType events kind)

{- | The French tax law. A sale in France is invoiced with its tax. A
purchase in another country of the Union adds nothing: the buyer owes the tax
and is owed the same.
-}
frenchTax :: [Term]
frenchTax =
    invoiced french 303 foodSoldInFrance (55 % 1000)
        <> invoiced french 306 serviceInFrance (20 % 100)
        <> [ term 309 inUnion (tax french (55 % 1000) TriggerReceiver (Named france))
           , term 310 inUnion (tax french (55 % 1000) (Named france) TriggerReceiver)
           ]
  where
    french = Collector france Nothing
    inUnion = WhenFulfilled (HasUserType events goodsBoughtInUnion)

{- | The Swiss tax law. What is delivered or done in Switzerland is invoiced
with its tax, and the State is owed and owes in francs whatever the price is
counted in: at the rate of the day of the delivery.
-}
swissTax :: [Term]
swissTax =
    invoiced swiss 311 foodDeliveredInSwitzerland (26 % 1000)
        <> invoiced swiss 314 serviceInSwitzerland (81 % 1000)
  where
    swiss = Collector switzerland (Just franc)

configuration :: [Payload]
configuration =
    [AddedAgentType (AgentType HType.AgentType u Nothing) | u <- [company, stateType]]
        <> [AddedAgent (Agent TType.Agent u company) | u <- [soleil, ratna, verger, givre, ocean, quai, glaces, jura]]
        <> [AddedAgent (Agent TType.Agent u stateType) | u <- [france, switzerland]]
        <> [AddedResourceType (ResourceType HType.ResourceType u Nothing) | u <- [euro, dollar, alphonso, kesar, apricot, pallet, seaFreight, storage, insurance, kilo, franc, roadFreight]]
        <> [ AddedResource (Resource TType.Resource lotA alphonso 18000)
           , AddedResource (Resource TType.Resource lotK kesar 2000)
           , -- a rate holds from its day until the next one is observed
             DefinedEquivalence (Equivalence dollar euro (92 % 100) (instant 3 2))
           , DefinedEquivalence (Equivalence dollar euro (90 % 100) (instant 3 20))
           , DefinedEquivalence (Equivalence dollar euro (91 % 100) (instant 5 4))
           , DefinedEquivalence (Equivalence euro franc (95 % 100) (instant 6 1))
           , DefinedEquivalence (Equivalence pallet alphonso 900 (instant 1 1))
           , DefinedEquivalence (Equivalence pallet kesar 900 (instant 1 1))
           , -- a kilo of either purée weighs a kilo: what lets a cost be split by weight
             DefinedEquivalence (Equivalence alphonso kilo 1 (instant 1 1))
           , DefinedEquivalence (Equivalence kesar kilo 1 (instant 1 1))
           , eventType rightsHandOver Nothing Rights
           , eventType goodsHandOver Nothing Control
           ]
        <> [eventType u (Just rightsHandOver) Rights | u <- [goodsBoughtAbroad, foodSoldInFrance, serviceInFrance, goodsBoughtInUnion, freightCarried, payment, foodDeliveredInSwitzerland, serviceInSwitzerland]]
        -- what is handed back is taxed as what was handed over: each type is under the one it undoes
        <> [eventType u (Just undone) RightsBack | (u, undone) <- [(foodReturnedInFrance, foodSoldInFrance), (serviceCreditedInFrance, serviceInFrance)]]
        <> [AddedCommitmentType (CommitmentType HType.CommitmentType u Nothing (HasType agents) (HasType agents) Anything (quantity "1")) | u <- [goodsOrder, moneyOwed, volume, call, serviceOrder, taxOwed]]
        <> [ AddedContractType
                ( ContractType
                    HType.ContractType
                    purchaseTerms
                    Nothing
                    -- "30 % on order, 70 % 45 days after shipment"
                    [ term 300 (WhenCommitted (HasUserType commitments goodsOrder)) (Schedules (part (3 % 10) BeforeAdditions []))
                    , term 301 (WhenFulfilled (HasUserType events goodsBoughtAbroad)) (Schedules (part (7 % 10) BeforeAdditions [AddDays 45]))
                    ]
                    OwnContracts
                )
           , AddedContractType
                ( ContractType
                    HType.ContractType
                    saleTerms
                    Nothing
                    -- "30 days after delivery, then the 15th of the month"
                    [term 302 (WhenFulfilled (HasUserType events foodSoldInFrance)) (Schedules (part 1 WithAdditions [AddDays 30, NextDayOfMonth 15]))]
                    OwnContracts
                )
           , AddedContractType (ContractType HType.ContractType plainTerms Nothing [] OwnContracts)
           , AddedContractType (ContractType HType.ContractType frenchTaxLaw Nothing frenchTax EveryExchange)
           , AddedContractType (ContractType HType.ContractType swissTaxLaw Nothing swissTax EveryExchange)
           , AddedContract (Contract TType.Contract purchaseContract purchaseTerms)
           , AddedContract (Contract TType.Contract saleContract saleTerms)
           ]
        <> [AddedContract (Contract TType.Contract u plainTerms) | u <- [freightContract, storageContract, apricotContract, glacesContract, carriageContract]]
        <> [ AddedProcessType (ProcessType HType.ProcessType deal Nothing mempty)
           , AddedProcess (Process TType.Process d1 deal)
           , AddedProcess (Process TType.Process d2 deal)
           ]

-- | The order of 2 March, its two payments and the shipment of 20 March.
purchase :: [Payload]
purchase =
    exchange
        purchaseContract
        (promise orderA goodsOrder (ratna, soleil) "18000" (of_ alphonso) (instant 3 2, instant 3 20))
        (promise owedA moneyOwed (soleil, ratna) "21600" (of_ dollar) (instant 3 2, instant 5 4))
        <> exchange
            purchaseContract
            (promise orderK goodsOrder (ratna, soleil) "2000" (of_ kesar) (instant 3 2, instant 3 20))
            (promise owedK moneyOwed (soleil, ratna) "3000" (of_ dollar) (instant 3 2, instant 5 4))
        <> [ happened pay1 payment (soleil, ratna) "7380" (of_ dollar) (instant 3 3)
           , fulfils pay1 owedA 6480
           , fulfils pay1 owedK 900
           , happened shipA goodsBoughtAbroad (ratna, soleil) "18000" (lot lotA) (instant 3 20)
           , happened shipK goodsBoughtAbroad (ratna, soleil) "2000" (lot lotK) (instant 3 20)
           , fulfils shipA orderA 18000
           , fulfils shipK orderK 2000
           , happened loadA goodsHandOver (ratna, ocean) "18000" (lot lotA) (instant 3 20)
           , happened loadK goodsHandOver (ratna, ocean) "2000" (lot lotK) (instant 3 20)
           , happened pay2 payment (soleil, ratna) "17220" (of_ dollar) (instant 5 4)
           , fulfils pay2 owedA 15120
           , fulfils pay2 owedK 2100
           ]

-- | The sea freight invoiced on 25 March, and the arrival of 30 April.
freight :: [Payload]
freight =
    exchange
        freightContract
        (promise freightOrder serviceOrder (ocean, soleil) "1" (of_ seaFreight) (instant 3 20, instant 3 25))
        (promise freightOwed moneyOwed (soleil, ocean) "2000" (of_ euro) (instant 3 20, instant 4 24))
        <> [ happened freightDone freightCarried (ocean, soleil) "1" (of_ seaFreight) (instant 3 25)
           , fulfils freightDone freightOrder 1
           , happened payFreight payment (soleil, ocean) "2000" (of_ euro) (instant 4 24)
           , fulfils payFreight freightOwed 2000
           , happened arriveA goodsHandOver (ocean, quai) "18000" (lot lotA) (instant 4 30)
           , happened arriveK goodsHandOver (ocean, quai) "2000" (lot lotK) (instant 4 30)
           ]

-- | The volume agreed on 15 April, the two calls delivered in May, and the payment of 12 June.
sale :: [Payload]
sale =
    exchange
        saleContract
        (promise givreVolume volume (soleil, givre) "9000" (of_ alphonso) (instant 4 15, instant 9 30))
        (promise givreOwes moneyOwed (givre, soleil) "20700" (of_ euro) (instant 4 15, instant 9 30))
        <> [ AddedCommitment (promise call1 call (soleil, givre) "4500" (of_ alphonso) (instant 4 28, instant 5 6)){within = Just givreVolume}
           , AddedCommitment (promise call2 call (soleil, givre) "2700" (of_ alphonso) (instant 5 12, instant 5 20)){within = Just givreVolume}
           , -- each delivery is two facts: the rights from the seller, the goods from the warehouse keeper
             happened sale1 foodSoldInFrance (soleil, givre) "4500" (lot lotA) (instant 5 6)
           , happened out1 goodsHandOver (quai, givre) "4500" (lot lotA) (instant 5 6)
           , fulfils sale1 call1 4500
           , happened sale2 foodSoldInFrance (soleil, givre) "2700" (lot lotA) (instant 5 20)
           , happened out2 goodsHandOver (quai, givre) "2700" (lot lotA) (instant 5 20)
           , fulfils sale2 call2 2700
           , happened payGivre payment (givre, soleil) "10919.25" (of_ euro) (instant 6 12)
           , fulfils payGivre givreOwes (1091925 % 100)
           ]

{- | The lines of the storage invoice of 1 June: the service, the count of
pallets it is invoiced on and its amount before tax.
-}
storageLines :: [(UUID, Integer, Integer)]
storageLines = [(storage, 23, 92), (storage, 18, 72), (storage, 18, 72), (storage, 15, 60), (insurance, 23, 46)]

-- | The commitment, what is owed in return and the event of the nth line of the storage invoice.
storageLine :: Word32 -> (UUID, UUID, UUID)
storageLine n = (nth (110 + 2 * n), nth (111 + 2 * n), nth (215 + n))

-- | One exchange per line of the invoice, payable on 1 July.
storageInvoice :: [Payload]
storageInvoice =
    concat
        [ exchange
            storageContract
            (promise ordered serviceOrder (quai, soleil) (whole pallets) (of_ service) (instant 6 1, instant 6 1))
            (promise owed moneyOwed (soleil, quai) (whole amount) (of_ euro) (instant 6 1, instant 7 1))
            <> [ happened done serviceInFrance (quai, soleil) (whole pallets) (of_ service) (instant 6 1)
               , fulfils done ordered (fromInteger pallets)
               ]
        | (n, (service, pallets, amount)) <- zip [0 ..] storageLines
        , let (ordered, owed, done) = storageLine n
        ]
  where
    whole = T.pack . show

-- | The purchase of 3 June in another country of the Union.
apricotPurchase :: [Payload]
apricotPurchase =
    exchange
        apricotContract
        (promise apricotOrder goodsOrder (verger, soleil) "3000" (of_ apricot) (instant 6 3, instant 6 3))
        (promise apricotOwed moneyOwed (soleil, verger) "3300" (of_ euro) (instant 6 3, instant 7 3))
        <> [ happened apricotIn goodsBoughtInUnion (verger, soleil) "3000" (of_ apricot) (instant 6 3)
           , fulfils apricotIn apricotOrder 3000
           ]

-- | The sale of 10 June delivered in Switzerland, and its carriage, invoiced in francs.
swissSale :: [Payload]
swissSale =
    exchange
        glacesContract
        (promise glacesOrder goodsOrder (soleil, glaces) "1000" (of_ apricot) (instant 6 10, instant 6 10))
        (promise glacesOwes moneyOwed (glaces, soleil) "2000" (of_ euro) (instant 6 10, instant 7 10))
        <> exchange
            carriageContract
            (promise carriageOrder serviceOrder (jura, soleil) "1" (of_ roadFreight) (instant 6 10, instant 6 10))
            (promise carriageOwed moneyOwed (soleil, jura) "300" (of_ franc) (instant 6 10, instant 7 10))
        <> [ happened apricotOut foodDeliveredInSwitzerland (soleil, glaces) "1000" (of_ apricot) (instant 6 10)
           , fulfils apricotOut glacesOrder 1000
           , happened carriageDone serviceInSwitzerland (jura, soleil) "1" (of_ roadFreight) (instant 6 10)
           , fulfils carriageDone carriageOrder 1
           ]

-- | Each lot is followed as a deal: its purchase and its sales are reconciled with it.
deals :: [Payload]
deals =
    [ Reconciled (Reconciliation 18000 shipA d1)
    , Reconciled (Reconciliation 2000 shipK d2)
    , Reconciled (Reconciliation 4500 sale1 d1)
    , Reconciled (Reconciliation 2700 sale2 d1)
    ]

journal :: [Payload]
journal = configuration <> purchase <> freight <> sale <> storageInvoice <> apricotPurchase <> swissSale <> deals

{- | A credit note, which the story does not hold: on 18 June Entrepôts du
Quai takes 36.00 € off the storage of the lot A-01. Soleil Import hands one
storage back for the deal D1, and the keeper owes 36.00 € in return, with the
storage invoice on 1 July.
-}
creditNote :: [Payload]
creditNote = creditFor storage

{- | The same credit note on a service of the keeper, whichever it is: the
deal need not have received it.
-}
creditFor :: UUID -> [Payload]
creditFor service =
    exchange
        storageContract
        (promise back serviceOrder (soleil, quai) "1" (of_ service) (instant 6 18, instant 6 18))
        (promise owedBack moneyOwed (quai, soleil) "36" (of_ euro) (instant 6 18, instant 7 1))
        <> [ happened credited serviceCreditedInFrance (soleil, quai) "1" (of_ service) (instant 6 18)
           , fulfils credited back 1
           , Reconciled (Reconciliation 1 credited d1)
           ]
  where
    (back, owedBack) = (nth 990, nth 991)

{- | Goods a customer sends back, which the story does not hold either: on
25 May Givre et Fils returns 100 kg of the lot A-01, and Soleil Import owes
it their price, 230.00 €, in return.
-}
customerReturn :: [Payload]
customerReturn =
    exchange
        saleContract
        (promise back goodsOrder (givre, soleil) "100" (of_ alphonso) (instant 5 25, instant 5 25))
        (promise owedBack moneyOwed (soleil, givre) "230" (of_ euro) (instant 5 25, instant 6 25))
        <> [ happened cameBack foodReturnedInFrance (givre, soleil) "100" (lot lotA) (instant 5 25)
           , fulfils cameBack back 100
           , Reconciled (Reconciliation 100 cameBack d1)
           ]
  where
    (back, owedBack) = (nth 994, nth 995)

credited, cameBack :: UUID
credited = nth 992
cameBack = nth 996

-- | The state after the journal, and after more facts.
importer :: State
importer = importerWith []

importerWith :: [Payload] -> State
importerWith more = replay (map processed (journal <> more))
