port module Main exposing (Example, main)

import Batch exposing (State(..))
import Browser
import Html exposing (Html, button, div, h2, input, label, p, span, text, textarea)
import Html.Attributes exposing (attribute, checked, class, for, id, spellcheck, type_, value)
import Html.Events exposing (onCheck, onClick, onInput)
import Json.Decode as D


type alias Example =
    { name : String, pattern : String, paths : String, hint : String }


type alias Model =
    { examples : List Example, selected : Example, pattern : String, paths : String, fold : Bool, serial : Int, state : State }


type Msg
    = Select Example
    | Pattern String
    | Paths String
    | Fold Bool
    | Stop
    | Run
    | Reply D.Value


port request : { id : Int, pattern : String, paths : String, fold : Bool, cancel : Bool } -> Cmd msg


port response : (D.Value -> msg) -> Sub msg


main : Program { first : Example, more : List Example } Model Msg
main =
    Browser.element
        { init = \flags -> run { examples = flags.first :: flags.more, selected = flags.first, pattern = flags.first.pattern, paths = flags.first.paths, fold = False, serial = 0, state = Running }
        , update = update
        , subscriptions = always (response Reply)
        , view = view
        }


send : Model -> Cmd Msg
send m =
    request { id = m.serial, pattern = m.pattern, paths = m.paths, fold = m.fold, cancel = m.state /= Running }


run : Model -> ( Model, Cmd Msg )
run m =
    let
        next : Model
        next =
            { m
                | serial = m.serial + 1
                , state =
                    if List.length (String.lines m.paths) > 512 || String.length m.pattern + String.length m.paths >= 16384 then
                        Failed "Use up to 512 paths and 16 KiB of input."

                    else
                        Running
            }
    in
    ( next, send next )


update : Msg -> Model -> ( Model, Cmd Msg )
update msg m =
    case msg of
        Select e ->
            run { m | selected = e, pattern = e.pattern, paths = e.paths, fold = False }

        Pattern s ->
            run { m | pattern = s }

        Paths s ->
            run { m | paths = s }

        Fold b ->
            run { m | fold = b }

        Run ->
            run m

        Stop ->
            ( { m | state = Stopped }, send { m | state = Stopped } )

        Reply raw ->
            ( { m | state = Batch.receive m.serial (List.length (String.lines m.paths)) m.state raw }, Cmd.none )


view : Model -> Html Msg
view m =
    let
        example : Example -> Html Msg
        example e =
            button
                [ onClick (Select e)
                , attribute "aria-pressed"
                    (if m.selected == e then
                        "true"

                     else
                        "false"
                    )
                ]
                [ text e.name ]
    in
    div []
        [ div [ class "tools" ] (List.map example m.examples ++ [ button [ class "reset", onClick (Select m.selected) ] [ text "↺ Reset" ] ])
        , div [ class "bench" ]
            [ div [ class "editor" ]
                [ label [ for "pattern" ] [ text "Pattern" ]
                , input [ id "pattern", value m.pattern, spellcheck False, onInput Pattern ] []
                , label [ for "paths" ] [ text "Paths · one per line" ]
                , textarea [ id "paths", spellcheck False, value m.paths, onInput Paths ] []
                , div [ class "actions" ]
                    [ label [] [ input [ type_ "checkbox", checked m.fold, onCheck Fold ] [], text " Ignore case" ]
                    , if m.state == Running then
                        button [ onClick Stop ] [ text "Cancel" ]

                      else
                        button [ onClick Run ] [ text "Run again" ]
                    ]
                ]
            , div [ class "results" ] [ h2 [] [ text "Results" ], div [ attribute "role" "status" ] [ report m ] ]
            ]
        , p [ class "hint" ] [ text m.selected.hint ]
        ]


report : Model -> Html Msg
report m =
    case m.state of
        Running ->
            text "Matching…"

        Stopped ->
            text "Canceled"

        Failed reason ->
            p [ class "error" ] [ text reason ]

        Done flags ->
            let
                row : String -> Bool -> Html Msg
                row path yes =
                    div
                        [ class
                            (if yes then
                                "hit"

                             else
                                "miss"
                            )
                        ]
                        [ span []
                            [ text
                                (if yes then
                                    "✓ Match"

                                 else
                                    "× Miss"
                                )
                            ]
                        , text
                            (if path == "" then
                                "(empty)"

                             else
                                path
                            )
                        ]
            in
            div [] (p [ class "count" ] [ text (String.fromInt (List.length (List.filter identity flags)) ++ " of " ++ String.fromInt (List.length flags) ++ " matched") ] :: List.map2 row (String.lines m.paths) flags)
