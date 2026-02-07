# Implementation Plan - Display Maneuver Text on Map

Display the instruction text of the current maneuver directly on the map using a `SymbolLayer` and `GeoJsonSource`. The text will update automatically as the user progresses through the route steps.

## User Review Required

> [!NOTE]
> We will strictly follow the request to **only display text** (no icons). The `SymbolLayer` will be configured with `textField` but without `iconImage`.

## Proposed Changes

### Android Native (`FlutterMapViewFactory.kt`)

#### [MODIFY] [FlutterMapViewFactory.kt](file:///Users/nguyentoan/App/map_sdk/flutter/vietmap-flutter-navigation/android/src/main/java/vn/vietmap/factory/FlutterMapViewFactory.kt)

1.  **Define Constants**:
    *   `MANEUVER_SOURCE_ID = "vietmap-maneuver-source"`
    *   `MANEUVER_LAYER_ID = "vietmap-maneuver-layer"`

2.  **Add Helper Methods**:
    *   `initManeuverLayer()`:
        *   Create a `GeoJsonSource` if it doesn't exist.
        *   Create a `SymbolLayer` linked to that source.
        *   Configure `textField` to use a data property (e.g., "instruction").
        *   Set text styling (color, halo, size) to ensure visibility.
        *   Add layer to the map style (above route line).
    *   `removeManeuverLayer()`:
        *   Remove the layer and source from the map style when navigation ends.
    *   `updateManeuverLocation(location: Point, text: String)`:
        *   Create a `Feature` from the location.
        *   Set the "instruction" property on the feature.
        *   Update the `GeoJsonSource` with this feature.

3.  **Lifecycle Integration**:
    *   **Start**: Call `initManeuverLayer()` inside `startNavigation()`.
    *   **Update**: Inside `onProgressChange()`, check if the `currentStepIndex` has changed. If so, retrieve the `maneuver` from the new step, extract `location` and `instruction`, and call `updateManeuverLocation()`.
    *   **End**: Call `removeManeuverLayer()` inside `finishNavigation()`.

## Verification Plan

### Manual Verification
*   **Compile**: Ensure the Android project compiles successfully.
*   **Runtime**:
    *   Start navigation.
    *   Observe the map.
    *   **Expected**: A text label showing the street name/instruction appears at the location of the next turn.
    *   **Expected**: As the vehicle passes a turn and the step updates, the text label moves to the next maneuver location and updates its content.
    *   **Expected**: When navigation stops, the label disappears.
