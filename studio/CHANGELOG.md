# Revision history

[Back to app](../)

## version 20 -- 2026-12-10

* A table that follows commitments can also show those that wait for a yes, with their status
* The journal can say that an event, a commitment or a contract is proposed, validated, cancelled or auto: the studio keeps these facts and still counts every item
* The configuration lists the tables shown to a client, each by its name, those that follow commitments included
* A table can say which table its rows open: the studio keeps it and does not show it
* A table can be made from the statement of an agent: the studio lists it by its name like the others
* A table can be made from what an agent owns and holds, goods or money: the studio lists it by its name like the others
* A table of what an agent owns and holds can say what to count in (kilos in pallets): the studio keeps it and does not show it
* A table can be made from where an agent stands towards another, month by month (its tax towards a State): the studio lists it by its name like the others
* A table can be made from what an agent received and handed over since the start of the month or of the year: the studio lists it by its name like the others
* A form that corrects an item says so in its title, where it said "Adding"
* The page of a Resource Type shows its equivalences (a price, an exchange rate, a pallet in kilos) and defines one
* An Event can be part of no process, like the payment of a tax: its form can be filled in with no Process Type, and a corrected Event leaves the processes that are no longer chosen
* The page of a Commitment says and corrects what makes it part of an exchange: its contract, the commitment it is given in return for, the broader one it is made within and the day it was agreed on
* The page of an Event says which commitments it fulfils and for how much, adds one and takes one back; the page of a Commitment lists the events that fulfil it
* A fact the engine refuses is no longer shown as accepted
* The reason of a refusal is shown whole, with the names of the items, and with the day and hour the refused fact was entered
* A menu entry with no Menu Title configured takes the Smallcard Title instead of showing an identifier
* A form says what its step still asks for, where the "Next" button used to wait without a word
* The page of a Contract Type says each of its terms in a sentence, adds one, corrects one in its place, removes one, and says whether they apply to its own contracts or to every exchange
* A display configured for Anything, the choice the form proposes first, now applies to every item that has no closer one
* The facts of one action reach the engine in the order they were made: an Event entered here is no longer refused its Process
* An Event can move a Resource Type (ten boards, 270 euros) and not only one Resource, as a Commitment already could

## version 19 -- 2026-12-09

* An Event Type says whether it hands over the rights on a resource, the resource itself, or the rights back (a return, a credit note)
* Messages can name their author
* A Value says the instant it holds from; the studio keeps and shows the latest one
* A Group Link says the instant it holds from; the studio writes links that hold from the beginning
* Commitments and Contract Types keep what places them in an agreement, written through the gateway
* A term that creates a commitment says among which agents it binds its parties
* An Expression can round a quantity to the unit or to the cent: to the nearest, up or down
* The journals of earlier versions cannot be read any more: start from a new one

## version 18 -- 2023-10-22

* Added buttons to create Events from a Process
* Display the related Processes in the Event
* Upgraded to GHC 9.4

## version 17 -- 2023-09-28

* Reworked message passing on the backend

## version 16 -- 2023-05-12

* Implemented all types on the backend

## version 15 -- 2023-04-28

* Improved Selenium automation
* Added (the uuid of) the scope in the GroupIdentfier zone fragment
* Improved Table View with values and better columns and
* Internal changes, fixes and improvements

## version 14 -- 2023-04-23

* Switch to work offline
* Selenium Automation to ease tests and fixtures
* User menu by default
* Improved home empty menu
* Internal changes, fixes and improvements

## version 13 -- 2023-04-08

* First draft on 3 micro-services and a shared Message lib
* Improved display of value selection in a deeplink
* Allow to display the qty, flow, provider and receiver in the display configuration of a commitment or event
* Allow to choose the Process Type when creating an Event
* Allow to choose the Processes related to an Event
* Display the reconciliations in the Process Viewpage
* Allow to unreconcile from the Process Viewpage
* Allow to link/reconcile two Events through the creation of a Process
* A sequence can have a name
* Reordered the steps of some AddPages
* Impoved the Fragment selection in the zone display configuration
* Added a Today button in the date selector
* Allow percentage as rational input fields
* Allow to change the display of the menu items
* Allow to choose which entity Types to display in the menu
* Internal changes and improvements

## version 12 -- 2023-01-20

* Added an "otherwise" binary operator in the Expression Editor
* improved the display of scopes during the deeplink selection
* Display the expression in the ValueType ViewPage
* Allow to select the Parent of a group in the Deeplink
* Allow to swap the first two lines in the expression editor

## version 11 -- 2023-01-11

* Better Scope selection
* Full configured entity display on the View Pages
* Ability to display the parent in the configured display
* Calendar to choose the date of a commitment/event
* Auto-select the resource (type) on an event/commitment
* Hierarchical behaviour of groups can be configured
* Improved UI
* Internal changes

## version 10 -- 2022-12-05

* Select the provider and receiver of an Event or Commitment
* Restrict what a group can contain
* Select the Identifiers of Groups in the Zone display of any entity
* User menu leading to filtered lists, switch to go back to admin menu
* Display Rational as Floats
* Choose the Resource or Resource Type of an Event or Commitment
* Restrict the Resources and Agents in the Event Type or Commitment Type
* Display the Commitment Type or Event Type as an arrow
* Show a type column in the table view
* Improved the View Page of events and commitments
* Improved UI
* Many internal changes

## version 9 -- 2022-11-14

* (draft) Ability to create a value based on another value dynamically depending on the current context
* Fixed identifier still appearing after removing the identifier type
* Improved error and status handling
* internal changes

## version 8 -- 2022-11-04

* Several UI fixes and improvements
* Full-page BSOD in case of JSON decode error
* Ability to change a Value Type or Identifier Type
* Added multiplication operator on expression

## version 7 -- 2022-10-30

* Define Values for any entities
* Use Rational number for the Values
* Allow to input a Rational like an Int, Float or Division
* Dynamically display values and expressions
* Several UI fixes and improvements
* Ability to define a Value or Identifier on a single entity
* Normalized URL structure
* ListPage and ViewPage for Identifier
* Display the Values on the View Pages
* Remove uuid from anywhere by defining a Zone Config
* Many internal changes

## version 6 -- 2022-10-17

* Improved UX of Scope selection
* Allow to select another value to construct an expression

## version 5 -- 2022-10-07

* Display new identifiers on existing entities
* First Draft of a Value pattern with expressions

## version 4 -- 2022-09-20

* Display groups with their identifiers

## version 3 -- 2022-08-26

* Better group management

## version 2 -- 2022-08-18

* Edit Page and View Page for all entities

## version 1 -- 2022-08-16

* Gigantic refactoring to allow future search feature
* UX improvements
* Fixed the display of the configured zones for all pages

## version 0 -- 2022-07-27

* First version with base entities and identification pattern

