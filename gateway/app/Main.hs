{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The gateway of Bazalt: its operations over HTTP and MCP, or one of them from the command line, behind the store.
module Main (main) where

import Control.Applicative ((<|>))
import Control.Concurrent (forkIO)
import Control.Monad (void)
import Data.Aeson (encode)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.Foldable (traverse_)
import Data.String (fromString)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Text.IO qualified as T
import GHC.IO.Encoding (setFileSystemEncoding)
import Gateway.App (Config (..), application)
import Gateway.Auth (token)
import Gateway.Catalogue (catalogue, ruled)
import Gateway.Cli (Called (..), Result (..), calling, describing, listing)
import Gateway.Engine (Engine)
import Gateway.Operation (Caller, Server (..), callerNamed)
import Gateway.Store (Store (..), newLink, stayConnected, storeEngine, waitForSync)
import Network.Wai.Handler.Warp qualified as Warp
import Options.Applicative qualified as Options
import Rea.State qualified as Rea
import System.Environment (lookupEnv)
import System.Exit (ExitCode (..), die, exitSuccess, exitWith)
import System.IO (hPutStrLn, hSetEncoding, stderr, stdout, utf8)
import System.Timeout (timeout)

-- | What the gateway is asked to do.
data Asked
    = -- | Serve the operations over HTTP and MCP, on this address and this port.
      Serve Store String Int
    | List
    | Describe Text
    | -- | Call one operation, for the agent who asks when one is named, on an input given as JSON or read from the standard input.
      Call Store (Maybe Caller) Text Text

asked :: Options.Parser Asked
asked =
    Options.hsubparser
        ( Options.command "serve" (Options.info serve (Options.progDesc "Serve the operations over HTTP and MCP. The gateway does this when no subcommand is given."))
            <> Options.command "list" (Options.info (pure List) (Options.progDesc "List the operations."))
            <> Options.command "describe" (Options.info (Describe <$> operation) (Options.progDesc "Say what an operation is for and the input it takes."))
            <> Options.command "call" (Options.info call (Options.progDesc "Call one operation on the journal of the store, print its answer as JSON, and exit with 0 when done, 1 when not, 2 when no answer came in time."))
        )
        <|> serve
  where
    serve =
        Serve
            <$> store
            -- Whoever reaches the gateway with its token can write as any agent: only the proxy in front should.
            <*> Options.strOption (Options.long "host" <> Options.value "127.0.0.1" <> Options.help "Address the gateway listens on. [default: 127.0.0.1]")
            <*> Options.option Options.auto (Options.long "port" <> Options.value 8082 <> Options.help "Port the gateway listens on. [default: 8082]")
    call =
        Call
            <$> store
            <*> Options.optional (Options.option (Options.maybeReader (callerNamed . T.pack)) (Options.long "as" <> Options.metavar "AGENT" <> Options.help "Identifier of the agent who asks: the author of the facts written."))
            <*> operation
            <*> Options.strArgument (Options.metavar "INPUT" <> Options.value "{}" <> Options.help "The input as JSON, or - to read it from the standard input. [default: {}]")
    operation = Options.strArgument (Options.metavar "OPERATION" <> Options.help "The name of an operation, as the subcommand list gives it.")
    store =
        Store
            <$> Options.strOption (Options.long "store_host" <> Options.value "localhost" <> Options.help "Hostname of the store. [default: localhost]")
            <*> Options.option Options.auto (Options.long "store_port" <> Options.value 8081 <> Options.help "Port of the store. [default: 8081]")
            <*> (seconds <$> Options.option Options.auto (Options.long "patience" <> Options.value 10 <> Options.help "Seconds a written fact waits for its answer, and a call for the journal of the store. [default: 10]"))
    seconds :: Int -> Int
    seconds = (* 1000000)

-- | The variable that holds the token every request must carry.
tokenVariable :: String
tokenVariable = "BAZALT_GATEWAY_TOKEN"

about :: Server
about =
    Server
        { serverName = "bazalt"
        , serverVersion = "0.1.0"
        , instructions =
            "Bazalt keeps the journal of an organization as REA facts: resources, events, agents, commitments, contracts, \
            \processes and groups, each with its types. Each tool is one operation: some read the state of the journal, \
            \the others write facts to it. In a new journal, lay down the configuration first (the types, then the agents, contracts and processes), \
            \then record what is agreed and what happens: the views answer from those facts alone. \
            \Every fact written is dated and kept; a mistake is corrected by another fact, never erased."
        }

main :: IO ()
main = do
    -- names and inputs are UTF-8 whatever the locale says: under another one an accent in an argument would be lost without a word
    setFileSystemEncoding utf8
    traverse_ (`hSetEncoding` utf8) [stdout, stderr]
    operations <- either (die . ("The catalogue of operations is not sound: " <>) . show) pure catalogue
    Options.execParser (Options.info (asked Options.<**> Options.helper) (Options.fullDesc <> Options.header "Bazalt Gateway")) >>= \case
        Serve store listenHost listenOn -> do
            secret <- maybe (die (tokenVariable <> " must hold the token every request carries.")) pure . (>>= token . T.pack) =<< lookupEnv tokenVariable
            hPutStrLn stderr ("Waiting for the journal of the store at " <> host store <> ":" <> show (port store) <> "...")
            engine <- behind store
            putStrLn ("Bazalt Gateway, serving on " <> listenHost <> ":" <> show listenOn)
            Warp.runSettings (Warp.setHost (fromString listenHost) (Warp.setPort listenOn Warp.defaultSettings)) (application Config{sharedToken = secret, server = about} operations engine)
        List -> T.putStr (listing operations)
        Describe name -> either (die . T.unpack) T.putStr (describing operations name)
        Call store caller name input -> do
            -- a server waits for its store, a call answers: nothing was done
            let reach = maybe (die ("The store at " <> host store <> ":" <> show (port store) <> " did not give its journal in time: nothing was done. --patience gives it longer.")) pure =<< timeout (patience store) (behind store)
            called <- calling operations reach caller name =<< if input == "-" then BS.getContents else pure (encodeUtf8 input)
            BL.putStr (encode called.answer <> "\n")
            case called.result of
                Done -> exitSuccess
                NotDone -> exitWith (ExitFailure 1)
                -- the gateway that serves sends again what has no answer; a call ends here
                NotKnown -> hPutStrLn stderr "No answer came in time, and a call does not send again: read what was written before calling again." *> exitWith (ExitFailure 2)

-- | The engine behind a store, once the journal of that store is read.
behind :: Store -> IO (Engine Rea.State)
behind store = do
    link <- newLink Rea.record Rea.empty
    void (forkIO (stayConnected store link))
    waitForSync link
    pure (storeEngine store ruled link)
