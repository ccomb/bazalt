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
- The **French State** collects a tax on sales.

Soleil Import follows each lot it buys as a **deal**: what the lot cost to
buy, to bring and to keep, and what its sales bring in.

## What is counted

Euros and US dollars. Kilos of alphonso mango purée, of kesar mango purée
and of apricot purée: three different things. Pallets: 900 kg of either
mango purée fill one pallet, and a started pallet is a pallet. Services:
sea freight, storage, insurance of the stock.

One dollar is worth 0.92 € on 2 March 2026, 0.90 € on 20 March and
0.91 € on 4 May. A rate holds from its day until the next one is observed:
on 3 March the dollar is still worth 0.92 €.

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
which 18,000 kg for deal D1. By weight, the freight is 1,800 € for D1 and
200 € for D2. Soleil Import pays the invoice on 24 April.

On 30 April the container arrives. Entrepôts du Quai now holds both lots:
20 pallets of A-01 and 3 pallets of K-01. It invoices storage from the
first count that follows, on Monday 4 May.

## The sale

On 15 April, Givre et Fils agrees to take 12,000 kg of alphonso purée over
the season for 25,200 €, that is 2.10 € per kg, payable "30 days after
delivery, then the 10th of the month". Sales of purée in France bear a tax
of 5.5 %, owed to the State at the end of the month plus 20 days.

| Called | Delivered on | Value | Tax | Owed by the customer | Due on |
|---|---|---|---|---|---|
| 4,500 kg | 6 May | 9,450.00 € | 519.75 € | 9,969.75 € | 10 June |
| 2,700 kg | 20 May | 5,670.00 € | 311.85 € | 5,981.85 € | 10 July |

Each delivery is two facts: Soleil Import hands over the rights to the
goods, and Entrepôts du Quai hands the goods themselves to Givre et Fils.

After 20 May: 12,000 kg promised, 7,200 kg called and delivered, 4,800 kg
left to call. The customer has called 60 % of its volume.

Givre et Fils pays 9,969.75 € on 9 June.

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
Piémont for 3,300 €, payable at 30 days: 3 July. The invoice bears no tax.
Soleil Import owes 5.5 % of it, 181.50 €, to the French State, and the
State owes it the same amount.

## What Soleil Import wants to know

**The deal D1 on 30 June**, once the storage of May is invoiced, in euros:

| | |
|---|---|
| Purchase: 21,600 $ at the rate of the shipment day | 19,440.00 € |
| Sea freight | 1,800.00 € |
| Storage and insurance | 288.00 € |
| Cost of the lot | 21,528.00 € |
| Cost per kg, over 18,000 kg | 1.196 € |
| Sold: 7,200 kg | 15,120.00 € |
| Cost of what was sold | 8,611.20 € |
| Margin | 6,508.80 € |

**Its position towards the French State:**

| Month | Tax due | Tax recoverable | Position |
|---|---|---|---|
| May | 831.60 € | 0.00 € | owes 831.60 € |
| June | 181.50 € | 249.90 € | is owed 68.40 € |

**What falls due, per day and per currency**, whether or not it has been
settled since:

| Day | Dollars | Euros |
|---|---|---|
| 2 March | pays 7,380 | |
| 24 April | | pays 2,000.00 |
| 4 May | pays 17,220 | |
| 10 June | | receives 9,969.75 |
| 20 June | | pays 831.60 to the State |
| 1 July | | pays 410.40 |
| 3 July | | pays 3,300.00 |
| 10 July | | receives 5,981.85 |
| 20 July | | pays 181.50 to the State, receives 249.90 from it |

On 15 June, what is still to come is every line from 20 June on: the
earlier ones have been paid or received.

## What must be refused

- A delivery to Givre et Fils of more than it called.
- A payment that fulfils a commitment that does not exist.
- An event whose provider is not allowed by its type: a hand-over of goods
  out of the warehouse, recorded with Givre et Fils as the one who hands
  them over, when that type only lets a warehouse keeper provide.
- A split of the freight when a lot has no equivalence to the unit asked
  for: the engine says which equivalence is missing, it does not count the
  lot as zero.
