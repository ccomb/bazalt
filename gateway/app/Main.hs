{-# LANGUAGE OverloadedStrings #-}

-- | The gateway of Bazalt: its operations over HTTP and MCP, behind the store.
module Main (main) where

import Control.Concurrent (forkIO)
import Control.Monad (void)
import Data.String (fromString)
import Data.Text qualified as T
import Gateway.App (Config (..), application)
import Gateway.Auth (token)
import Gateway.Catalogue (catalogue, ruled)
import Gateway.Operation (Server (..))
import Gateway.Store (Store (..), newLink, stayConnected, storeEngine, waitForSync)
import Network.Wai.Handler.Warp qualified as Warp
import Options.Applicative qualified as Options
import Rea.State qualified as Rea
import System.Environment (lookupEnv)
import System.Exit (die)

data Options = Options
    { store :: Store
    , listenHost :: String
    , listenOn :: Int
    }

options :: Options.Parser Options
options =
    Options
        <$> ( Store
                <$> Options.strOption (Options.long "store_host" <> Options.value "localhost" <> Options.help "Hostname of the store. [default: localhost]")
                <*> Options.option Options.auto (Options.long "store_port" <> Options.value 8081 <> Options.help "Port of the store. [default: 8081]")
                <*> (seconds <$> Options.option Options.auto (Options.long "patience" <> Options.value 10 <> Options.help "Seconds a written fact waits for its answer. [default: 10]"))
            )
        -- Whoever reaches the gateway with its token can write as any agent: only the proxy in front should.
        <*> Options.strOption (Options.long "host" <> Options.value "127.0.0.1" <> Options.help "Address the gateway listens on. [default: 127.0.0.1]")
        <*> Options.option Options.auto (Options.long "port" <> Options.value 8082 <> Options.help "Port the gateway listens on. [default: 8082]")
  where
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
    Options{store, listenHost, listenOn} <- Options.execParser (Options.info (options Options.<**> Options.helper) (Options.fullDesc <> Options.header "Bazalt Gateway"))
    secret <- maybe (die (tokenVariable <> " must hold the token every request carries.")) pure . (>>= token . T.pack) =<< lookupEnv tokenVariable
    operations <- either (die . ("The catalogue of operations is not sound: " <>) . show) pure catalogue
    link <- newLink Rea.record Rea.empty
    void (forkIO (stayConnected store link))
    putStrLn ("Waiting for the journal of the store at " <> host store <> ":" <> show (port store) <> "...")
    waitForSync link
    putStrLn ("Bazalt Gateway, serving on " <> listenHost <> ":" <> show listenOn)
    Warp.runSettings (Warp.setHost (fromString listenHost) (Warp.setPort listenOn Warp.defaultSettings)) (application Config{sharedToken = secret, server = about} operations (storeEngine store ruled link))
