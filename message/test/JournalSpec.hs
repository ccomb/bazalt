{-# LANGUAGE LambdaCase #-}

module JournalSpec (spec) where

import Data.Aeson (Value (..), decode, encode)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString.Lazy.Char8 qualified as BL
import Data.UUID (nil)
import Message (JournalError (..), Message (..), readMessages, writable)
import MessageFlow (MessageFlow (Requested))
import Metadata (Metadata (..))
import Payload (Payload (RemovedAgent))
import System.FilePath ((</>))
import System.IO.Temp (withSystemTempDirectory)
import Test.Hspec (Spec, describe, it, shouldBe, shouldSatisfy)

spec :: Spec
spec = describe "Journal" $ do
    it "stops on the first undecodable line, naming it" $
        withSystemTempDirectory "journal" $ \dir -> do
            let path = dir </> "messagestore.txt"
                valid = Message (Metadata nil 0 [] Requested Nothing Nothing) (RemovedAgent nil)
            BL.writeFile path $ BL.unlines [encode valid, BL.pack "{not json}"]
            r <- readMessages path
            r `shouldSatisfy` \case
                Left (BadLine _ 2 _) -> True
                _ -> False
    it "reads a line written before a message said a status: it says none" $ do
        let valid = Message (Metadata nil 0 [] Requested Nothing Nothing) (RemovedAgent nil)
            without = \case
                Object fields -> Object (without <$> KeyMap.delete (Key.fromString "status") fields)
                other -> other
        (decode . encode . without =<< decode (encode valid)) `shouldBe` Just valid
    it "reads a missing journal as an empty one" $
        withSystemTempDirectory "journal" $ \dir -> do
            r <- readMessages (dir </> "absent.txt")
            r `shouldBe` Right []
    it "says that a journal in a missing folder cannot be written" $
        withSystemTempDirectory "journal" $ \dir -> do
            r <- writable (dir </> "absent" </> "messagestore.txt")
            r `shouldSatisfy` \case
                Left (Unwritable _ _) -> True
                Left (Unreadable _ _) -> False
                Left (BadLine{}) -> False
                Right () -> False
    it "finds writable a journal that does not exist yet, and leaves it empty" $
        withSystemTempDirectory "journal" $ \dir -> do
            let path = dir </> "messagestore.txt"
            writable path >>= (`shouldBe` Right ())
            readMessages path >>= (`shouldBe` Right [])
