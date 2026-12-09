{-# LANGUAGE OverloadedStrings #-}

{- | The API and MCP reach the same operations, so one token guards both.
Only the health check answers a caller that has none.
-}
module AuthSpec (spec) where

import Data.ByteString.Lazy (ByteString)
import Data.Maybe (isJust, isNothing)
import Gateway.Auth (bearerAuth, token)
import Network.HTTP.Types (RequestHeaders, status200)
import Network.Wai (Request, responseLBS)
import Test.Hspec
import Toy

-- | One request to each guarded place, with the given headers.
guarded :: [(RequestHeaders -> Request, ByteString)]
guarded =
    [ (asking "POST" ["api", "v1", "count_notes"], "{}")
    , (asking "GET" ["api", "v1", "openapi.json"], "")
    , (asking "POST" ["mcp"], "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"ping\"}")
    ]

-- | The status each guarded place answers to these headers.
statuses :: RequestHeaders -> IO [Int]
statuses hdrs = do
    app <- toyApp
    mapM (\(request, payload) -> status <$> send app (request hdrs) payload) guarded

spec :: Spec
spec = do
    describe "the token" $ do
        it "opens the API and MCP" $
            statuses bearer `shouldReturn` [200, 200, 200]

        it "is asked of a request that carries none, in the body every refusal has" $ do
            app <- toyApp
            reply <- send app (asking "POST" ["api", "v1", "count_notes"] []) "{}"
            statuses [] `shouldReturn` [401, 401, 401]
            field ["error", "code"] reply `shouldBe` Just "unauthorized"

        it "is refused when it is another, however close" $
            mapM (\sent -> statuses [("Authorization", sent)]) ["Bearer wrong!", "Bearer secre", "Bearer secrets", "Bearer ", "bearer secret", "Basic secret", "secret"]
                `shouldReturn` replicate 7 [401, 401, 401]

        it "is the secret without the blank around it, such as the newline that ends a file" $ do
            padded <- maybe (fail "the token is blank") pure (token " secret\n")
            reply <- send (bearerAuth padded (\_ respond -> respond (responseLBS status200 [] ""))) (asking "GET" ["api"] bearer) ""
            status reply `shouldBe` 200

        it "cannot be blank, which would let in whoever sends none" $ do
            map (isNothing . token) ["", "   "] `shouldBe` [True, True]
            isJust (token "secret") `shouldBe` True

    describe "the health check" $
        it "answers a caller that has no token" $ do
            app <- toyApp
            reply <- send app (asking "GET" ["health"] []) ""
            (status reply, field ["status"] reply) `shouldBe` (200, Just "ok")
