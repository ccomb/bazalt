module Words exposing (Words, all, cell, english, french, spoken)

{-| What the page says by itself, in each language it speaks. The names of the
tables, their headings and the items are those of the journal, and what the
gateway answers in sentences is given as it is.
-}

import Sheet exposing (Cell(..), Status(..))


{-| A language is one value of this type, so that none can lack a word.
-}
type alias Words =
    { code : String
    , ownName : String
    , tables : String
    , table : String
    , menu : String
    , breadcrumb : String
    , glance : String
    , asOf : String
    , asOfHint : String
    , today : String
    , loading : String
    , tryAgain : String
    , noTable : String
    , onlyPerContract : String
    , noRow : String
    , search : String
    , countedIn : String
    , rows : Int -> String
    , kept : Int -> Int -> String
    , more : Int -> String
    , toApprove : Int -> String
    , problems : Int -> String
    , problemsBelow : Int -> String
    , status : Status -> String
    , day : String -> String
    , month : String -> String
    , mark : String
    , unreadable : String -> String
    , answered : Int -> String
    , notAnAddress : String -> String
    , late : String
    , unreachable : String
    , toCheck : String
    , nothingToCheck : String
    , waits : String
    , waiting : Int -> String
    , counts : String
    , counting : Int -> String
    , entered : Maybe String -> { day : String, hour : String } -> String
    , happened : String -> String
    , due : String -> String
    , contract : String
    , noContract : String
    , leftOut : Int -> String
    , approve : String
    , approveAll : String
    , refuse : String
    , refuseSurely : String
    , refuseContract : String
    , keep : String
    , refuseFirst : List String -> String
    , notYet : String
    , close : String
    }


all : List Words
all =
    [ english, french ]


{-| The first language the page speaks among those asked for, as a browser
writes them (`fr-CA`), and English when it speaks none.
-}
spoken : List String -> Words
spoken asked =
    List.filterMap (\one -> List.filter (\words -> List.head (String.split "-" (String.toLower one)) == Just words.code) all |> List.head) asked
        |> List.head
        |> Maybe.withDefault english


english : Words
english =
    let
        counted =
            several ((==) 1)
    in
    { code = "en"
    , ownName = "English"
    , tables = "Tables"
    , table = "Table"
    , menu = "Menu"
    , breadcrumb = "Breadcrumb"
    , glance = "At a glance"
    , asOf = "As of"
    , asOfHint = "The day the tables are read as of"
    , today = "Today"
    , loading = "Loading"
    , tryAgain = "Try again"
    , noTable = "The journal holds no table."
    , onlyPerContract = "Every table of this journal follows one contract, and none lists the contracts to open it from."
    , noRow = "This table keeps no row."
    , search = "Search in this table"
    , countedIn = "Counted in"
    , rows = \n -> counted n "row" "rows"
    , kept = \n whole -> String.fromInt n ++ " of " ++ counted whole "row" "rows" ++ ", totals hidden"
    , more = \n -> "and " ++ String.fromInt n ++ " more"
    , toApprove = \n -> String.fromInt n ++ " to approve"
    , problems = \n -> counted n "problem" "problems"
    , problemsBelow = \n -> counted n "problem" "problems" ++ ": some figures are missing or to check"
    , status =
        \status ->
            case status of
                Proposed ->
                    "proposed"

                Validated ->
                    "validated"

                Cancelled ->
                    "cancelled"

                Auto ->
                    "auto"
    , day = identity
    , month = identity
    , mark = "."
    , unreadable = \why -> "The answer of the service cannot be read. " ++ why
    , answered = \code -> "The service answered with the status " ++ String.fromInt code ++ "."
    , notAnAddress = \address -> "This address cannot be asked for: " ++ address
    , late = "The service did not answer in time."
    , unreachable = "The service cannot be reached."
    , toCheck = "To check"
    , nothingToCheck = "Nothing is left to check."
    , waits = "waiting"
    , waiting = \n -> String.fromInt n ++ " waiting"
    , counts = "already counts"
    , counting = \n -> counted n "already counts" "already count"
    , entered = \who at -> "entered " ++ (Maybe.map (\name -> "by " ++ name ++ ", ") who |> Maybe.withDefault "") ++ at.day ++ " " ++ at.hour
    , happened = \day -> "on " ++ day
    , due = \day -> "due " ++ day
    , contract = "Contract"
    , noContract = "No contract"
    , leftOut = \n -> counted n "entry between other agents is not shown." "entries between other agents are not shown."
    , approve = "Approve"
    , approveAll = "Approve all"
    , refuse = "Refuse"
    , refuseSurely = "Confirm the refusal"
    , refuseContract = "Refuse with what it promises"
    , keep = "Keep"
    , refuseFirst = \items -> "To refuse first: " ++ String.join "; " items
    , notYet = "The answer was sent, and the engine has not confirmed it yet. Read the list again in a moment."
    , close = "Close"
    }


{-| French counts nothing in the singular: 0 ligne, 1 ligne, 2 lignes.
-}
french : Words
french =
    let
        counted =
            several (\n -> n < 2)
    in
    { code = "fr"
    , ownName = "Français"
    , tables = "Tableaux"
    , table = "Tableau"
    , menu = "Menu"
    , breadcrumb = "Fil d’Ariane"
    , glance = "Vue d’ensemble"
    , asOf = "Au"
    , asOfHint = "Le jour auquel les tableaux sont lus"
    , today = "Aujourd’hui"
    , loading = "Chargement"
    , tryAgain = "Réessayer"
    , noTable = "Le journal ne contient aucun tableau."
    , onlyPerContract = "Chaque tableau de ce journal suit un contrat, et aucun ne liste les contrats d’où l’ouvrir."
    , noRow = "Ce tableau n’a aucune ligne."
    , search = "Chercher dans ce tableau"
    , countedIn = "Compté en"
    , rows = \n -> counted n "ligne" "lignes"
    , kept = \n whole -> counted n "ligne" "lignes" ++ " sur " ++ String.fromInt whole ++ ", totaux masqués"
    , more = \n -> "et " ++ counted n "autre" "autres"
    , toApprove = \n -> String.fromInt n ++ " à approuver"
    , problems = \n -> counted n "problème" "problèmes"
    , problemsBelow = \n -> counted n "problème" "problèmes" ++ "\u{00A0}: des montants manquent ou sont à vérifier"
    , status =
        \status ->
            case status of
                Proposed ->
                    "proposé"

                Validated ->
                    "validé"

                Cancelled ->
                    "annulé"

                Auto ->
                    "auto"
    , day = turned
    , month = turned
    , mark = ","
    , unreadable = \why -> "La réponse du service est illisible. " ++ why
    , answered = \code -> "Le service a répondu par le code " ++ String.fromInt code ++ "."
    , notAnAddress = \address -> "Cette adresse ne peut pas être demandée\u{00A0}: " ++ address
    , late = "Le service n’a pas répondu à temps."
    , unreachable = "Le service est injoignable."
    , toCheck = "À vérifier"
    , nothingToCheck = "Il n’y a plus rien à vérifier."
    , waits = "en attente"
    , waiting = \n -> String.fromInt n ++ " en attente"
    , counts = "compte déjà"
    , counting = \n -> counted n "compte déjà" "comptent déjà"
    , entered = \who at -> "saisi " ++ (Maybe.map (\name -> "par " ++ name ++ " ") who |> Maybe.withDefault "") ++ "le " ++ turned at.day ++ " à " ++ at.hour
    , happened = \day -> "le " ++ turned day
    , due = \day -> "échéance le " ++ turned day
    , contract = "Contrat"
    , noContract = "Sans contrat"
    , leftOut = \n -> counted n "saisie entre d’autres participants n’est pas montrée." "saisies entre d’autres participants ne sont pas montrées."
    , approve = "Valider"
    , approveAll = "Tout valider"
    , refuse = "Refuser"
    , refuseSurely = "Confirmer le refus"
    , refuseContract = "Refuser avec ce qu’il promet"
    , keep = "Garder"
    , refuseFirst = \items -> "À refuser d’abord\u{00A0}: " ++ String.join "\u{00A0}; " items
    , notYet = "La réponse est envoyée, et le moteur ne l’a pas encore confirmée. Relisez la liste dans un instant."
    , close = "Fermer"
    }


{-| So many of something, in the singular for the numbers a language says so.
-}
several : (Int -> Bool) -> Int -> String -> String -> String
several singular n one many =
    String.fromInt n
        ++ " "
        ++ (if singular n then
                one

            else
                many
           )


{-| 2026-06-20 is written 20/06/2026, and 2026-06 is written 06/2026.
-}
turned : String -> String
turned =
    String.split "-" >> List.reverse >> String.join "/"


{-| What a cell says, as it is searched for: an amount as a person types it.
-}
cell : Words -> Cell -> String
cell words said =
    case said of
        Blank ->
            ""

        OnDay day ->
            words.day day

        InMonth month ->
            words.month month

        Names item ->
            item.name

        Counts total ->
            String.replace "." words.mark (String.fromFloat total.amount) ++ " " ++ total.unit.name

        Stands status ->
            words.status status
