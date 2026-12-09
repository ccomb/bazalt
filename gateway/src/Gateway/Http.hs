{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

{- | The HTTP API: every operation of the registry as a route.

@POST \/api\/v1\/\<operation_name\>@ takes the input as a JSON body and
answers the output as JSON. @GET \/api\/v1\/openapi.json@ describes those
routes, from the registry alone. @GET \/health@ says the gateway is up.

A refusal is a status and a body @{"error": {"code": …, "message": …}}@, the
message being a sentence that says what to do next. A command answers what
became of each message it asked to write, under the status that sums them up.
-}
module Gateway.Http (httpApp, replied) where

import Data.Aeson (ToJSON, Value (..), eitherDecode, encode, object, (.=))
import Data.Aeson.Key (fromText)
import Data.Aeson.Types (Pair)
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Text qualified as T
import Gateway.Auth (ErrorCode (..), callerOf, codeText, errorFields)
import Gateway.Engine (Answer (..), Engine, execute, newContext)
import Gateway.Operation (About (..), Caller, Operation, OperationName, Outcome (..), Refusal (..), Registry, Run (..), Server (..), about, findOperation, inputSchema, nameText, operations, outcomesField, outcomesJson, outputSchema, overall, run, sentence)
import Network.HTTP.Types (Status, hContentType, status200, status202, status400, status404, status422)
import Network.Wai (Application, Response, pathInfo, requestHeaders, requestMethod, responseLBS, strictRequestBody)

-- | The HTTP API of a gateway that serves this registry on this engine.
httpApp :: forall s. Server -> Registry s -> Engine s -> Application
httpApp server registry engine req respond = case (requestMethod req, pathInfo req) of
    ("GET", ["health"]) -> respond (jsonResponse status200 (object ["status" .= ("ok" :: Text)]))
    ("GET", ["api", "v1", "openapi.json"]) -> respond (jsonResponse status200 (openApi server registry))
    ("POST", ["api", "v1", name]) -> call name >>= respond
    _ -> respond (refuse status404 NotFoundCode "Nothing is served at this address with this method. Call an operation with POST /api/v1/<operation_name>; GET /api/v1/openapi.json lists the operations.")
  where
    call :: Text -> IO Response
    call name = either pure id $ do
        operation <- maybe (Left (refuse status404 NotFoundCode ("There is no operation named " <> name <> ". GET /api/v1/openapi.json lists the operations."))) Right (findOperation name registry)
        caller <- first (refuse status400 InvalidInputCode) (callerOf (requestHeaders req))
        pure (either (pure . notJson) (running operation caller) . eitherDecode =<< strictRequestBody req)
    running :: Operation s -> Maybe Caller -> Value -> IO Response
    running operation caller input = do
        context <- newContext caller
        answered <$> execute engine context operation input
    notJson :: String -> Response
    notJson err = answered (Left (InvalidInput ("The body is not JSON: " <> T.pack err <> ". Send the input as a JSON object, {} when the operation takes none.")))

{- | The answer to a call that ran: the output, or the refusal under the
status that tells its kind. 'openApi' describes each status a command answers
here, and a test holds the two together.
-}
answered :: Either Refusal Answer -> Response
answered = uncurry jsonResponse . replied

-- | The same answer before it is a response: its status and its body. The command line gives the same.
replied :: Either Refusal Answer -> (Status, Value)
replied = \case
    Left refused -> refused `under` sentence refused
    Right (Output output) -> (status200, output)
    Right (Outcomes messages) -> case overall (map snd messages) of
        Processed -> (status200, Object (outcomesJson messages))
        -- Taken, and not known to be done.
        Pending -> (status202, Object (outcomesJson messages))
        Refused _ -> (status422, Object (errorFields RefusedCode "The engine refused at least one message of this command. See the outcome of each; those marked processed were written." <> outcomesJson messages))
  where
    refused `under` message = case refused of
        InvalidInput _ -> (status400, Object (errorFields InvalidInputCode message))
        Unprocessable _ -> (status422, Object (errorFields RefusedCode message))
        NotFound _ -> (status404, Object (errorFields NotFoundCode message))

refuse :: Status -> ErrorCode -> Text -> Response
refuse status code = jsonResponse status . errorFields code

jsonResponse :: (ToJSON a) => Status -> a -> Response
jsonResponse status = responseLBS status [(hContentType, "application/json")] . encode

-- ---------------------------------------------------------------------------
-- The OpenAPI document
-- ---------------------------------------------------------------------------

-- | The description of the API, one path for each operation of the registry.
openApi :: forall s. Server -> Registry s -> Value
openApi server registry =
    object
        [ "openapi" .= ("3.0.3" :: Text)
        , "info" .= object ["title" .= serverName server, "version" .= serverVersion server, "description" .= instructions server]
        , "paths" .= object [fromText ("/api/v1/" <> nameText named) .= object ["post" .= route entry] | entry@(named, _) <- operations registry]
        , "components" .= object ["schemas" .= object ["Error" .= errorSchema]]
        ]
  where
    route :: (OperationName, Operation s) -> Value
    route (named, operation) =
        object
            [ "operationId" .= nameText named
            , "summary" .= title (about operation)
            , "description" .= description (about operation)
            , "requestBody" .= object ["required" .= True, "content" .= json (inputSchema operation)]
            , "responses" .= object (answers operation)
            ]
    -- What 'answered' can answer: every operation its output or a refusal, a
    -- command also what became of its messages when not all were written.
    answers :: Operation s -> [Pair]
    answers operation =
        [ "200" .= answer "The output of the operation." (outputSchema operation)
        , "default" .= answer "A refusal: what is wrong, and what to do next." (object ["$ref" .= ("#/components/schemas/Error" :: Text)])
        ]
            <> case run operation of
                Query _ -> []
                Command _ ->
                    [ "202" .= answer "The messages were taken, and at least one has no answer yet: it may still be written." (outputSchema operation)
                    , "422" .= answer "A refusal. When the engine refused a message, `outcomes` says what became of each; those marked processed were written." (refusalSchema [outcomesField])
                    ]
    answer :: Text -> Value -> Value
    answer said schema = object ["description" .= said, "content" .= json schema]
    json :: Value -> Value
    json schema = object ["application/json" .= object ["schema" .= schema]]

-- | The schema of what 'errorFields' writes.
errorSchema :: Value
errorSchema = refusalSchema []

-- | The schema of a refusal: what 'errorFields' writes, and the fields it may carry beside.
refusalSchema :: [Pair] -> Value
refusalSchema beside =
    object
        [ "type" .= ("object" :: Text)
        , "required" .= ["error" :: Text]
        , "properties" .= object (("error" .= said) : beside)
        ]
  where
    said :: Value
    said =
        object
            [ "type" .= ("object" :: Text)
            , "required" .= ["code" :: Text, "message"]
            , "properties"
                .= object
                    [ "code" .= object ["type" .= ("string" :: Text), "enum" .= map codeText [minBound ..]]
                    , "message" .= object ["type" .= ("string" :: Text)]
                    ]
            ]
