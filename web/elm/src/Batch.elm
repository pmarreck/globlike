module Batch exposing (State(..), receive)

import Json.Decode as D


type State
    = Running
    | Done (List Bool)
    | Failed String
    | Stopped


receive : Int -> Int -> State -> D.Value -> State
receive current count state raw =
    if state /= Running then
        state

    else
        case D.decodeValue (D.field "id" D.int) raw of
            Ok id ->
                if id /= current then
                    state

                else
                    case D.decodeValue (D.oneOf [ D.map Failed (D.field "error" D.string), D.map Done (D.field "matches" (D.list D.bool)) ]) raw of
                        Ok (Done rows) ->
                            if List.length rows == count then
                                Done rows

                            else
                                Failed "Incomplete results"

                        Ok other ->
                            other

                        Err _ ->
                            Failed "Invalid matcher response"

            Err _ ->
                Failed "Missing request ID"
