# Case: a fruit importer

An invented case, inspired by real situations
([ADR 0009](../adr/0009-tests-from-invented-cases.md)). Every name and
every figure is made up. It is told in business language first
([ADR 0006](../adr/0006-rea-coverage-through-cases.md)); the tests replay
it and check each figure below.

## Who

- **Soleil Import**, in France, imports fruit purées and sells them to
  food makers.
- **Ratna Orchards**, in India, produces mango purée.
- **Verger du Piémont**, in Italy, produces apricot purée.
- **Givre et Fils**, in France, makes ice cream.
- **Océan Transit** carries containers by sea.
- **Entrepôts du Quai**, in France, keeps goods for others.
- **Glaces du Léman**, in Switzerland, makes ice cream.
- **Transports du Jura**, in Switzerland, carries goods by road.
- The **French State** collects a tax on sales.
- The **Swiss State** collects its own tax, in Swiss francs.

Soleil Import follows each lot it buys as a **deal**: what the lot cost to
buy, to bring and to keep, and what its sales bring in.

## What is counted

Euros, US dollars and Swiss francs. Kilos of alphonso mango purée, of
kesar mango purée and of apricot purée: three different things. Pallets:
900 kg of either mango purée fill one pallet, and a started pallet is a
pallet. Services: sea freight, road freight, storage, insurance of the
stock.

One dollar is worth 0.92 € on 2 March 2026, 0.90 € on 20 March and
0.91 € on 4 May. A rate holds from its day until the next one is observed:
on 3 March the dollar is still worth 0.92 €. From 1 June, one euro is
worth 0.95 Swiss franc.

## The purchase

On 2 March, Soleil Import orders from Ratna Orchards, under terms "30 % on
order, 70 % 45 days after shipment":

| Lot | Deal | Goods | Agreed in return | Price |
|---|---|---|---|---|
| A-01 | D1 | 18,000 kg of alphonso purée | 21,600 $ | 1.20 $ per kg |
| K-01 | D2 | 2,000 kg of kesar purée | 3,000 $ | 1.50 $ per kg |

The order makes 30 % fall due at once: 6,480 $ and 900 $. Soleil Import
pays 7,380 $ on 3 March.

On 20 March the container is loaded. The two lots now belong to Soleil
Import, and Océan Transit has them. The shipment makes the remaining 70 %
fall due 45 days later, on 4 May: 15,120 $ and 2,100 $. Soleil Import pays
17,220 $ that day.

## The freight

On 25 March, Océan Transit invoices 2,000 € for the container, with no
tax, payable at 30 days: 24 April. The container carried 20,000 kg, of
which 18,000 kg for deal D1. By weight, a kilo of one purée counting as a
kilo of another, the freight is 1,800 € for D1 and 200 € for D2. Soleil Import pays the invoice on 24 April.

On 30 April the container arrives. Entrepôts du Quai now holds both lots:
20 pallets of A-01 and 3 pallets of K-01. It invoices storage from the
first count that follows, on Monday 4 May.

## The sale

On 15 April, Givre et Fils agrees to take 9,000 kg of alphonso purée over
the season, which ends on 30 September, for 20,700 €, that is 2.30 € per
kg, payable "30 days after delivery, then the 15th of the month". Sales of
purée in France bear a tax of 5.5 %. Every tax of this case belongs to the
month of the delivery or of the invoice that bears it, and is settled with
its State at the end of that month plus 20 days, whether Soleil Import owes
it or recovers it.

| Called on | Called | Delivered on | Value | Tax | Owed by the customer | Due on |
|---|---|---|---|---|---|---|
| 28 April | 4,500 kg | 6 May | 10,350.00 € | 569.25 € | 10,919.25 € | 15 June |
| 12 May | 2,700 kg | 20 May | 6,210.00 € | 341.55 € | 6,551.55 € | 15 July |

Each delivery is two facts: Soleil Import hands over the rights to the
goods, and Entrepôts du Quai hands the goods themselves to Givre et Fils.

With its call of 28 April the customer has called half of its volume. With
the one of 12 May it has called 80 %, past the three quarters at which
Soleil Import wants a warning. After the delivery of 20 May: 9,000 kg
promised, 7,200 kg called and delivered, 1,800 kg left to call.

Givre et Fils pays 10,919.25 € on 12 June.

## The stock

On 31 May, Soleil Import owns 10,800 kg of lot A-01 and 2,000 kg of lot
K-01. It holds none of it: Entrepôts du Quai has 12 pallets of the first
and 3 pallets of the second.

## The storage invoice

On 1 June, Entrepôts du Quai invoices May, payable on 1 July. Storage is
4 € per pallet and per week, on the count of each Monday. Insurance is
0.1 % of 2,000 € per pallet, on the highest count of the month. The
invoice names no lot.

| Line | Count | Amount | Lot A-01 | Lot K-01 |
|---|---|---|---|---|
| Storage, week of 4 May | 23 pallets | 92.00 € | 20 pallets: 80.00 € | 3 pallets: 12.00 € |
| Storage, week of 11 May | 18 pallets | 72.00 € | 15 pallets: 60.00 € | 3 pallets: 12.00 € |
| Storage, week of 18 May | 18 pallets | 72.00 € | 15 pallets: 60.00 € | 3 pallets: 12.00 € |
| Storage, week of 25 May | 15 pallets | 60.00 € | 12 pallets: 48.00 € | 3 pallets: 12.00 € |
| Insurance, peak of May | 23 pallets | 46.00 € | peak 20: 40.00 € | peak 3: 6.00 € |
| Total before tax | | 342.00 € | 288.00 € | 54.00 € |

Services in France bear a tax of 20 %: 68.40 €. Soleil Import owes
410.40 € to Entrepôts du Quai, and the State owes it 68.40 €.

## A purchase in another country of the Union

On 3 June, Soleil Import buys 3,000 kg of apricot purée from Verger du
Piémont for 3,300 €, delivered that day and payable at 30 days: 3 July. The
invoice bears no tax.
Soleil Import owes 5.5 % of it, 181.50 €, to the French State, and the
State owes it the same amount.

## A sale delivered in another country

On 10 June, Soleil Import sells 1,000 kg of apricot purée to Glaces du
Léman, delivered in Switzerland, for 2,000 €, payable at 30 days: 10 July.
Food delivered in Switzerland bears a Swiss tax of 2.6 %: 52.00 € are added
to what the customer owes, 2,052.00 €. Soleil Import owes that tax to the
Swiss State in francs, at the rate of the day of the delivery: 49.40 francs.

Transports du Jura carries the goods that day for 300 francs, payable at
30 days: 10 July. Services in Switzerland bear a Swiss tax of 8.1 %:
24.30 francs. Soleil Import owes 324.30 francs to the carrier, and the Swiss
State owes it 24.30 francs.

Like every tax of the case, both belong to June and are settled at the end
of the month plus 20 days: 20 July. The apricot purée belongs to no lot and
no deal: the deals D1 and D2 are what they were before this sale.

## What Soleil Import wants to know

**The deal D1 on 30 June**, once the storage of May is invoiced, in euros:

| | |
|---|---|
| Purchase: 21,600 $ at the rate of the shipment day | 19,440.00 € |
| Sea freight | 1,800.00 € |
| Storage and insurance | 288.00 € |
| Cost of the lot | 21,528.00 € |
| Cost per kg, over 18,000 kg | 1.196 € |
| Sold: 7,200 kg | 16,560.00 € |
| Cost of what was sold | 8,611.20 € |
| Margin | 7,948.80 € |

**Its position towards the French State**, in euros:

| Month | Tax due | Tax recoverable | Position |
|---|---|---|---|
| May | 910.80 € | 0.00 € | owes 910.80 € |
| June | 181.50 € | 249.90 € | is owed 68.40 € |

**Its position towards the Swiss State**, in francs:

| Month | Tax due | Tax recoverable | Position |
|---|---|---|---|
| June | 49.40 francs | 24.30 francs | owes 25.10 francs |

**What falls due, per day and per currency**, whether or not it has been
settled since:

| Day | Dollars | Euros | Swiss francs |
|---|---|---|---|
| 2 March | pays 7,380 | | |
| 24 April | | pays 2,000.00 | |
| 4 May | pays 17,220 | | |
| 15 June | | receives 10,919.25 | |
| 20 June | | pays 910.80 to the French State | |
| 1 July | | pays 410.40 | |
| 3 July | | pays 3,300.00 | |
| 10 July | | receives 2,052.00 | pays 324.30 |
| 15 July | | receives 6,551.55 | |
| 20 July | | pays 181.50 to the French State, receives 249.90 from it | pays 49.40 to the Swiss State, receives 24.30 from it |
| 30 September | | receives 4,140.00 | |

The last line is the part of the volume that Givre et Fils has not called
yet: 1,800 kg at 2.30 €. Nothing says when it will be delivered, so it
falls due on the date agreed for the whole volume, and bears no tax before
it is delivered.

On 16 June, what is still to come is every line from 20 June on: the
earlier ones have been paid or received.

## A credit note

On 18 June, Entrepôts du Quai takes 36.00 € off the storage of the lot
A-01, with the same tax of 20 %: it owes Soleil Import 43.20 €, on 1 July
like its invoice. Nothing is entered as a negative amount. Soleil Import
hands one storage back to the keeper, for the deal D1, and the keeper owes
36.00 € in return. The event is a "service credited in France", a kind of
event that hands rights back
([ADR 0027](../adr/0027-credit-note-as-return.md)).

The figures above are those before this credit. After it:

- the deal D1 costs 21,492.00 €, which is 1.194 € per kg. What was sold
  cost 8,596.80 € and the margin is 7,963.20 €;
- Soleil Import owes the French State 188.70 € for June instead of
  181.50 €: the 7.20 € of tax it had recovered go back;
- on 1 July it pays 410.40 € and receives 43.20 €.

## A price lowered

On 22 June, Ratna Orchards takes 540.00 € off the price of the lot A-01,
with no tax, and owes them to Soleil Import on 22 July. No goods come
back: the lot stays 18,000 kg. Soleil Import hands back one "price
reduction", a resource type made for it, for the deal D1, and the grower
owes 540.00 € in return. Naming the purée instead would leave Soleil
Import one kilo short in its stock.

After the credit note above and this reduction:

- the deal D1 costs 20,952.00 €, which is 1.164 € per kg. What was sold
  cost 8,380.80 € and the margin is 8,179.20 €;
- Soleil Import still owns 10,800 kg of the lot A-01;
- on 22 July it receives 540.00 €.

## Goods a customer returns

With neither the credit note nor the price lowered above: on 25 May,
Givre et Fils returns 100 kg of the lot A-01, and Soleil Import owes it their price, 230.00 €, with the tax of
5.5 %: 242.65 €. The event is a "food returned in France".

- the deal D1 has sold 7,100 kg for 16,330.00 €. What was sold cost
  8,491.60 € and the margin is 7,838.40 €; its cost is unchanged;
- the French State owes Soleil Import 12.65 € for May, against the
  910.80 € it owes the State.

## What must be refused

- A delivery to Givre et Fils of more than it called.
- A payment that fulfils a commitment that does not exist.
- An event whose provider is not allowed by its type: a hand-over of goods
  out of the warehouse, recorded with Givre et Fils as the one who hands
  them over, when that type only lets a warehouse keeper provide.
- A split of the freight when a lot on board has no equivalence to the unit
  asked for: the engine says which equivalence is missing, it does not count the
  lot as zero.
