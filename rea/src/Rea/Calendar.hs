{-# LANGUAGE LambdaCase #-}

{- | Days. An instant falls on its day in universal time, everywhere: due
dates, periods and daily totals all count the same days.
-}
module Rea.Calendar (
    dayOf,
    startOf,
    monthOf,
    dueDay,
) where

import ContractType.Term (DueStep (..))
import Data.Time.Calendar (Day, addDays, dayPeriod, fromGregorian, gregorianMonthLength, toGregorian)
import Data.Time.Calendar.Month (Month)
import Data.Time.Clock (UTCTime (..))
import Data.Time.Clock.POSIX (POSIXTime, posixSecondsToUTCTime, utcTimeToPOSIXSeconds)

-- | The day an instant falls on.
dayOf :: POSIXTime -> Day
dayOf = utctDay . posixSecondsToUTCTime

-- | The first instant of a day.
startOf :: Day -> POSIXTime
startOf day = utcTimeToPOSIXSeconds (UTCTime day 0)

monthOf :: Day -> Month
monthOf = dayPeriod

-- | The day reached from another one by the steps of a due date, in order.
dueDay :: [DueStep] -> Day -> Day
dueDay steps day = foldl' (flip step) day steps

step :: DueStep -> Day -> Day
step = \case
    AddDays n -> addDays (fromIntegral n)
    EndOfMonth -> \day ->
        let (year, month, _) = toGregorian day
         in fromGregorian year month (gregorianMonthLength year month)
    -- a month too short for that day ends on its last day: "the 31st" of April is the 30th
    NextDayOfMonth n -> \day ->
        let (year, month, _) = toGregorian day
            thisMonth = fromGregorian year month n
            nextMonth
                | month == 12 = fromGregorian (year + 1) 1 n
                | otherwise = fromGregorian year (month + 1) n
         in if thisMonth >= day then thisMonth else nextMonth
