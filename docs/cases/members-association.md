# Case: a members' association

An invented case, inspired by real situations
([ADR 0009](../adr/0009-tests-from-invented-cases.md)). Every name and
every figure is made up. The tests replay it and check each figure below.

## Who

- **Les Jardiniers du Canal**, an association.
- Its members: **Ada**, **Blaise** and **Chloé**.

## What is counted

Euros, and memberships: one membership per member and per year.

## The fee

The yearly fee depends on two things the association knows about each
member: a **step**, which carries an index, and an **employment type**,
which carries a rate. The fee is the index times the rate.

| Member | Step | Index | Employment type | Rate | Fee for 2026 |
|---|---|---|---|---|---|
| Ada | Step 7 | 600 | Full time | 0.4 | 240 € |
| Blaise | Step 4 | 450 | Full time | 0.4 | 180 € |
| Chloé | Step 7 | 600 | Part time | 0.2 | 120 € |

Correcting the rate of an employment type changes the fee of every member
who has it, with nothing else to touch.

The fees of this case are counted to the cent. An association that counts
its fees in whole euros says so in the rule itself: a fee of 202.50 € is
then 203 €, and it is still nobody's job to type it. An association that
decides it for the fees of 2028 onwards gives the rule a step that holds
from a day, 0.01 € then 1 € from 1 January 2028: the fees agreed before
keep their cents.

## The year 2026

On 5 January the association grants each of the three a membership for
2026, in return for the fee, to be paid by 31 March.

- Ada pays 100 € on 15 January and 140 € on 10 March.
- Blaise pays 200 € on 20 January: 20 € more than he owes.
- Chloé pays nothing.

## The year 2027

From 1 January 2027 the rate of full time is 0.5. The fees of 2026 stay as
they are. On 5 January 2027 the association grants Ada a membership for
2027: her fee is 600 times 0.5, which makes 300 €.

On 5 January 2027 the association also grants Blaise a membership for
2027: his fee is 450 times 0.5, 225 €. On 1 March 2027 Blaise moves from
step 4 to step 7. The fee he owes for 2026 stays 180 €, and the one of 2027
stays 225 €. The membership he is granted on 5 January 2028 has a fee of
600 times 0.5, 300 €.

## What the association wants to know

On 31 March:

| Member | Fee | Paid towards the fee | Left to pay | Paid in excess |
|---|---|---|---|---|
| Ada | 240 € | 240 € | 0 € | 0 € |
| Blaise | 180 € | 180 € | 0 € | 20 € |
| Chloé | 120 € | 0 € | 120 € | 0 € |

The association has received 440 €.

The 20 € Blaise paid in excess fulfil nothing. With the rate of full time
corrected to 0.45, his fee becomes 202.50 €, and the association assigns
his whole payment to it: 200 € paid towards the fee, 2.50 € left to pay,
nothing in excess.

## What must be refused

- A payment assigned to a fee for more than what is left to pay on it.
- A membership granted to an agent who is not a person.
