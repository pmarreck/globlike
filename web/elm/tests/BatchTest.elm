module BatchTest exposing (suite)

import Batch exposing (State(..), receive)
import Expect
import Json.Encode as E
import Test exposing (Test, describe, test)


reply : E.Value
reply =
    E.object [ ( "id", E.int 1 ), ( "matches", E.list E.bool [ True, False ] ) ]


suite : Test
suite =
    describe "Worker replies"
        [ test "current" <| \_ -> receive 1 2 Running reply |> Expect.equal (Done [ True, False ])
        , test "late" <| \_ -> receive 2 2 Running reply |> Expect.equal Running
        , test "canceled" <| \_ -> receive 1 2 Stopped reply |> Expect.equal Stopped
        , test "truncated" <| \_ -> receive 1 3 Running reply |> Expect.equal (Failed "Incomplete results")
        , test "malformed" <| \_ -> receive 1 2 Running E.null |> Expect.equal (Failed "Missing request ID")
        ]
