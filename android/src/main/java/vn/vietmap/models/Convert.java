
package vn.vietmap.models;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Point;
import android.util.DisplayMetrics;
import android.util.Log;

import com.mapbox.geojson.Polygon;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import vn.vietmap.vietmapsdk.camera.CameraPosition;
import vn.vietmap.vietmapsdk.camera.CameraUpdate;
import vn.vietmap.vietmapsdk.camera.CameraUpdateFactory;
import vn.vietmap.vietmapsdk.geometry.LatLng;
import vn.vietmap.vietmapsdk.geometry.LatLngBounds;
import vn.vietmap.vietmapsdk.maps.VietMapGL;

/**
 * Conversions between JSON-like values and VietmapGL data types.
 */
public class Convert {

  private static final String TAG = "Convert";

  static boolean toBoolean(Object o) {
    return (Boolean) o;
  }

  static CameraPosition toCameraPosition(Object o) {
    final Map<?, ?> data = toMap(o);
    final CameraPosition.Builder builder = new CameraPosition.Builder();
    builder.bearing(toFloat(data.get("bearing")));
    builder.target(toLatLng(data.get("target")));
    builder.tilt(toFloat(data.get("tilt")));
    builder.zoom(toFloat(data.get("zoom")));
    return builder.build();
  }

  static boolean isScrollByCameraUpdate(Object o) {
    return toString(toList(o).get(0)).equals("scrollBy");
  }

  static CameraUpdate toCameraUpdate(Object o, VietMapGL vietmapGL, float density) {
    final List<?> data = toList(o);
    switch (toString(data.get(0))) {
      case "newCameraPosition":
        return CameraUpdateFactory.newCameraPosition(toCameraPosition(data.get(1)));
      case "newLatLng":
        return CameraUpdateFactory.newLatLng(toLatLng(data.get(1)));
      case "newLatLngBounds":
        return CameraUpdateFactory.newLatLngBounds(
            toLatLngBounds(data.get(1)),
            toPixels(data.get(2), density),
            toPixels(data.get(3), density),
            toPixels(data.get(4), density),
            toPixels(data.get(5), density));
      case "newLatLngZoom":
        return CameraUpdateFactory.newLatLngZoom(toLatLng(data.get(1)), toFloat(data.get(2)));
      case "scrollBy":
        vietmapGL.scrollBy(
            toFractionalPixels(data.get(1), density), toFractionalPixels(data.get(2), density));
        return null;
      case "zoomBy":
        if (data.size() == 2) {
          return CameraUpdateFactory.zoomBy(toFloat(data.get(1)));
        } else {
          return CameraUpdateFactory.zoomBy(toFloat(data.get(1)), toPoint(data.get(2), density));
        }
      case "zoomIn":
        return CameraUpdateFactory.zoomIn();
      case "zoomOut":
        return CameraUpdateFactory.zoomOut();
      case "zoomTo":
        return CameraUpdateFactory.zoomTo(toFloat(data.get(1)));
      case "bearingTo":
        return CameraUpdateFactory.bearingTo(toFloat(data.get(1)));
      case "tiltTo":
        return CameraUpdateFactory.tiltTo(toFloat(data.get(1)));
      default:
        throw new IllegalArgumentException("Cannot interpret " + o + " as CameraUpdate");
    }
  }

  static double toDouble(Object o) {
    return ((Number) o).doubleValue();
  }

  static float toFloat(Object o) {
    return ((Number) o).floatValue();
  }

  static Float toFloatWrapper(Object o) {
    return (o == null) ? null : toFloat(o);
  }

  static int toInt(Object o) {
    return ((Number) o).intValue();
  }

  public static Object toJson(CameraPosition position) {
    if (position == null) {
      return null;
    }
    final Map<String, Object> data = new HashMap<>();
    data.put("bearing", position.bearing);
    data.put("target", toJson(position.target));
    data.put("tilt", position.tilt);
    data.put("zoom", position.zoom);
    return data;
  }

  private static Object toJson(LatLng latLng) {
    return Arrays.asList(latLng.getLatitude(), latLng.getLongitude());
  }

  static LatLng toLatLng(Object o) {
    final List<?> data = toList(o);
    return new LatLng(toDouble(data.get(0)), toDouble(data.get(1)));
  }

  static LatLngBounds toLatLngBounds(Object o) {
    if (o == null) {
      return null;
    }
    final List<?> data = toList(o);
    LatLng[] boundsArray = new LatLng[] { toLatLng(data.get(0)), toLatLng(data.get(1)) };
    List<LatLng> bounds = Arrays.asList(boundsArray);
    LatLngBounds.Builder builder = new LatLngBounds.Builder();
    builder.includes(bounds);
    return builder.build();
  }

  static List<LatLng> toLatLngList(Object o, boolean flippedOrder) {
    if (o == null) {
      return null;
    }
    final List<?> data = toList(o);
    List<LatLng> latLngList = new ArrayList<>();
    for (int i = 0; i < data.size(); i++) {
      final List<?> coords = toList(data.get(i));
      if (flippedOrder) {
        latLngList.add(new LatLng(toDouble(coords.get(1)), toDouble(coords.get(0))));
      } else {
        latLngList.add(new LatLng(toDouble(coords.get(0)), toDouble(coords.get(1))));
      }
    }
    return latLngList;
  }

  private static List<List<LatLng>> toLatLngListList(Object o) {
    if (o == null) {
      return null;
    }
    final List<?> data = toList(o);
    List<List<LatLng>> latLngListList = new ArrayList<>();
    for (int i = 0; i < data.size(); i++) {
      List<LatLng> latLngList = toLatLngList(data.get(i), false);
      latLngListList.add(latLngList);
    }
    return latLngListList;
  }

  static Polygon interpretListLatLng(List<List<LatLng>> geometry) {
    List<List<com.mapbox.geojson.Point>> points = new ArrayList<>(geometry.size());
    for (List<LatLng> innerGeometry : geometry) {
      List<com.mapbox.geojson.Point> innerPoints = new ArrayList<>(innerGeometry.size());
      for (LatLng latLng : innerGeometry) {
        innerPoints.add(
            com.mapbox.geojson.Point.fromLngLat(latLng.getLongitude(), latLng.getLatitude()));
      }
      points.add(innerPoints);
    }
    return Polygon.fromLngLats(points);
  }

  static List<?> toList(Object o) {
    return (List<?>) o;
  }

  static long toLong(Object o) {
    return ((Number) o).longValue();
  }

  static Map<?, ?> toMap(Object o) {
    return (Map<?, ?>) o;
  }

  private static float toFractionalPixels(Object o, float density) {
    return toFloat(o) * density;
  }

  static int toPixels(Object o, float density) {
    return (int) toFractionalPixels(o, density);
  }

  private static Point toPoint(Object o, float density) {
    final List<?> data = toList(o);
    return new Point(toPixels(data.get(0), density), toPixels(data.get(1), density));
  }

  static String toString(Object o) {
    return (String) o;
  }

  static void interpretVietmapGLOptions(Object o, VietmapGLOptionsSink sink, Context context) {
    final DisplayMetrics metrics = context.getResources().getDisplayMetrics();
    final Map<?, ?> data = toMap(o);
    final Object cameraTargetBounds = data.get("cameraTargetBounds");
    if (cameraTargetBounds != null) {
      final List<?> targetData = toList(cameraTargetBounds);
      sink.setCameraTargetBounds(toLatLngBounds(targetData.get(0)));
    }
    final Object compassEnabled = data.get("compassEnabled");
    if (compassEnabled != null) {
      sink.setCompassEnabled(toBoolean(compassEnabled));
    }
    final Object styleString = data.get("styleString");
    if (styleString != null) {
      sink.setStyleString(toString(styleString));
    }
    final Object minMaxZoomPreference = data.get("minMaxZoomPreference");
    if (minMaxZoomPreference != null) {
      final List<?> zoomPreferenceData = toList(minMaxZoomPreference);
      sink.setMinMaxZoomPreference( //
          toFloatWrapper(zoomPreferenceData.get(0)), //
          toFloatWrapper(zoomPreferenceData.get(1)));
    }
    final Object rotateGesturesEnabled = data.get("rotateGesturesEnabled");
    if (rotateGesturesEnabled != null) {
      sink.setRotateGesturesEnabled(toBoolean(rotateGesturesEnabled));
    }
    final Object scrollGesturesEnabled = data.get("scrollGesturesEnabled");
    if (scrollGesturesEnabled != null) {
      sink.setScrollGesturesEnabled(toBoolean(scrollGesturesEnabled));
    }
    final Object tiltGesturesEnabled = data.get("tiltGesturesEnabled");
    if (tiltGesturesEnabled != null) {
      sink.setTiltGesturesEnabled(toBoolean(tiltGesturesEnabled));
    }
    final Object trackCameraPosition = data.get("trackCameraPosition");
    if (trackCameraPosition != null) {
      sink.setTrackCameraPosition(toBoolean(trackCameraPosition));
    }
    final Object zoomGesturesEnabled = data.get("zoomGesturesEnabled");
    if (zoomGesturesEnabled != null) {
      sink.setZoomGesturesEnabled(toBoolean(zoomGesturesEnabled));
    }
    final Object myLocationEnabled = data.get("myLocationEnabled");
    if (myLocationEnabled != null) {
      sink.setMyLocationEnabled(toBoolean(myLocationEnabled));
    }
    final Object myLocationTrackingMode = data.get("myLocationTrackingMode");
    if (myLocationTrackingMode != null) {
      sink.setMyLocationTrackingMode(toInt(myLocationTrackingMode));
    }
    final Object myLocationRenderMode = data.get("myLocationRenderMode");
    if (myLocationRenderMode != null) {
      sink.setMyLocationRenderMode(toInt(myLocationRenderMode));
    }
    final Object logoViewMargins = data.get("logoViewMargins");
    if (logoViewMargins != null) {
      final List logoViewMarginsData = toList(logoViewMargins);
      final Point point = toPoint(logoViewMarginsData, metrics.density);
      sink.setLogoViewMargins(point.x, point.y);
    }
    final Object compassGravity = data.get("compassViewPosition");
    if (compassGravity != null) {
      sink.setCompassGravity(toInt(compassGravity));
    }
    final Object compassViewMargins = data.get("compassViewMargins");
    if (compassViewMargins != null) {
      final List compassViewMarginsData = toList(compassViewMargins);
      final Point point = toPoint(compassViewMarginsData, metrics.density);
      sink.setCompassViewMargins(point.x, point.y);
    }
    final Object attributionButtonGravity = data.get("attributionButtonPosition");
    if (attributionButtonGravity != null) {
      sink.setAttributionButtonGravity(toInt(attributionButtonGravity));
    }
    final Object attributionButtonMargins = data.get("attributionButtonMargins");
    if (attributionButtonMargins != null) {
      final List attributionButtonMarginsData = toList(attributionButtonMargins);
      final Point point = toPoint(attributionButtonMarginsData, metrics.density);
      sink.setAttributionButtonMargins(point.x, point.y);
    }
  }

  static Map<String, String> translationGuide = new HashMap<>();

  static {
    // === ARRIVE (Đến nơi) ===
    translationGuide.put("arrive", "Bạn đã đến nơi");
    translationGuide.put("arrive_left", "Điểm đến nằm bên trái");
    translationGuide.put("arrive_right", "Điểm đến nằm bên phải");
    translationGuide.put("arrive_straight", "Điểm đến nằm phía trước");

    // === CONTINUE (Tiếp tục) ===
    translationGuide.put("continue", "Tiếp tục đi vào ");
    translationGuide.put("continue_left", "Đi theo hướng bên trái vào ");
    translationGuide.put("continue_right", "Đi theo hướng bên phải vào ");
    translationGuide.put("continue_straight", "Đi thẳng vào ");
    translationGuide.put("continue_uturn", "Quay đầu lại vào ");
    translationGuide.put("continue_sharp_left", "Rẽ ngoặt sang trái vào ");
    translationGuide.put("continue_sharp_right", "Rẽ ngoặt sang phải vào ");
    translationGuide.put("continue_slight_left", "Đi chếch sang trái vào ");
    translationGuide.put("continue_slight_right", "Đi chếch sang phải vào ");

    // === TURN (Rẽ) ===
    translationGuide.put("turn_left", "Rẽ trái vào ");
    translationGuide.put("turn_right", "Rẽ phải vào ");
    translationGuide.put("turn_sharp_left", "Rẽ ngoặt sang trái vào ");
    translationGuide.put("turn_sharp_right", "Rẽ ngoặt sang phải vào ");
    translationGuide.put("turn_slight_right", "Rẽ chếch sang phải vào ");
    translationGuide.put("turn_slight_left", "Rẽ chếch sang trái vào ");
    translationGuide.put("turn_straight", "Tiếp tục đi thẳng vào ");

    // === TURN - uturn ===
    translationGuide.put("turn_uturn", "Quay đầu vào ");

    // === UTURN (Quay đầu) ===
    translationGuide.put("uturn", "Quay đầu vào ");
    translationGuide.put("uturn_left", "Quay đầu sang trái vào ");
    translationGuide.put("uturn_right", "Quay đầu sang phải vào ");

    // === DEPART (Xuất phát) ===
    translationGuide.put("depart", "Xuất phát vào ");
    translationGuide.put("depart_left", "Xuất phát về hướng trái vào ");
    translationGuide.put("depart_right", "Xuất phát về hướng phải vào ");
    translationGuide.put("depart_straight", "Xuất phát đi thẳng vào ");

    // === END OF ROAD (Cuối đường) ===
    translationGuide.put("end of road", "Tại cuối đường ");
    translationGuide.put("end_of_road_left", "Tại cuối đường rẽ trái vào ");
    translationGuide.put("end_of_road_right", "Tại cuối đường rẽ phải vào ");
    translationGuide.put("end_of_road_straight", "Tại cuối đường đi thẳng vào ");
    translationGuide.put("end_of_road_uturn", "Tại cuối đường quay đầu vào ");

    // === FORK (Ngã rẽ) ===
    translationGuide.put("fork_left", "Đi theo nhánh trái vào ");
    translationGuide.put("fork_right", "Đi theo nhánh phải vào ");
    translationGuide.put("fork_slight_left", "Đi theo nhánh chếch trái vào ");
    translationGuide.put("fork_slight_right", "Đi theo nhánh chếch phải vào ");
    translationGuide.put("fork_straight", "Đi thẳng qua ngã rẽ vào ");

    // === MERGE (Nhập làn) ===
    translationGuide.put("merge_left", "Nhập làn trái vào ");
    translationGuide.put("merge_right", "Nhập làn phải vào ");
    translationGuide.put("merge_slight_left", "Nhập làn chếch trái vào ");
    translationGuide.put("merge_slight_right", "Nhập làn chếch phải vào ");
    translationGuide.put("merge_straight", "Nhập làn đi thẳng vào ");

    // === ON RAMP (Lên đường cao tốc) ===
    translationGuide.put("on_ramp_left", "Lên cao tốc bên trái vào ");
    translationGuide.put("on_ramp_right", "Lên cao tốc bên phải vào ");
    translationGuide.put("on_ramp_sharp_left", "Lên cao tốc ngoặt trái vào ");
    translationGuide.put("on_ramp_sharp_right", "Lên cao tốc ngoặt phải vào ");
    translationGuide.put("on_ramp_slight_left", "Lên cao tốc chếch trái vào ");
    translationGuide.put("on_ramp_slight_right", "Lên cao tốc chếch phải vào ");
    translationGuide.put("on_ramp_straight", "Lên cao tốc đi thẳng vào ");

    // === OFF RAMP (Rời đường cao tốc) ===
    translationGuide.put("off_ramp_left", "Rời cao tốc sang bên trái vào ");
    translationGuide.put("off_ramp_right", "Rời cao tốc sang bên phải vào ");
    translationGuide.put("off_ramp_slight_left", "Rời cao tốc chếch trái vào ");
    translationGuide.put("off_ramp_slight_right", "Rời cao tốc chếch phải vào ");

    // === EXIT (Lối ra) ===
    translationGuide.put("exit_left", "Đi theo lối ra bên trái vào ");
    translationGuide.put("exit_right", "Đi theo lối ra bên phải vào ");
    translationGuide.put("exit_slight_left", "Đi theo lối ra chếch trái vào ");
    translationGuide.put("exit_slight_right", "Đi theo lối ra chếch phải vào ");

    // === KEEP (Giữ làn) ===
    translationGuide.put("keep_left", "Đi bên trái vào ");
    translationGuide.put("keep_right", "Đi bên phải vào ");
    translationGuide.put("keep_straight", "Tiếp tục đi thẳng vào ");

    // === ROUNDABOUT (Vòng xuyến) ===
    translationGuide.put("roundabout", "Tại vòng xuyến ");
    translationGuide.put("roundabout_left", "Tại vòng xuyến rẽ trái vào ");
    translationGuide.put("roundabout_right", "Tại vòng xuyến rẽ phải vào ");
    translationGuide.put("roundabout_sharp_left", "Tại vòng xuyến rẽ ngoặt trái vào ");
    translationGuide.put("roundabout_sharp_right", "Tại vòng xuyến rẽ ngoặt phải vào ");
    translationGuide.put("roundabout_slight_left", "Tại vòng xuyến rẽ chếch trái vào ");
    translationGuide.put("roundabout_slight_right", "Tại vòng xuyến rẽ chếch phải vào ");
    translationGuide.put("roundabout_straight", "Tại vòng xuyến đi thẳng vào ");

    // === ROTARY (Vòng xoay lớn) ===
    translationGuide.put("rotary", "Tại vòng xoay ");
    translationGuide.put("rotary_left", "Tại vòng xoay rẽ trái vào ");
    translationGuide.put("rotary_right", "Tại vòng xoay rẽ phải vào ");
    translationGuide.put("rotary_sharp_left", "Tại vòng xoay rẽ ngoặt trái vào ");
    translationGuide.put("rotary_sharp_right", "Tại vòng xoay rẽ ngoặt phải vào ");
    translationGuide.put("rotary_slight_left", "Tại vòng xoay rẽ chếch trái vào ");
    translationGuide.put("rotary_slight_right", "Tại vòng xoay rẽ chếch phải vào ");
    translationGuide.put("rotary_straight", "Tại vòng xoay đi thẳng vào ");

    // === NEW NAME (Đường đổi tên) ===
    translationGuide.put("new name", "Tiếp tục vào ");
    translationGuide.put("new_name_left", "Tiếp tục sang trái vào ");
    translationGuide.put("new_name_right", "Tiếp tục sang phải vào ");
    translationGuide.put("new_name_sharp_left", "Tiếp tục ngoặt trái vào ");
    translationGuide.put("new_name_sharp_right", "Tiếp tục ngoặt phải vào ");
    translationGuide.put("new_name_slight_left", "Tiếp tục chếch trái vào ");
    translationGuide.put("new_name_slight_right", "Tiếp tục chếch phải vào ");
    translationGuide.put("new_name_straight", "Tiếp tục đi thẳng vào ");

    // === NOTIFICATION (Thông báo) ===
    translationGuide.put("notification_left", "Chú ý bên trái ");
    translationGuide.put("notification_right", "Chú ý bên phải ");
    translationGuide.put("notification_sharp_left", "Chú ý ngoặt trái ");
    translationGuide.put("notification_sharp_right", "Chú ý ngoặt phải ");
    translationGuide.put("notification_slight_left", "Chú ý chếch trái ");
    translationGuide.put("notification_slight_right", "Chú ý chếch phải ");
    translationGuide.put("notification_straight", "Chú ý phía trước ");

    // === INVALID (Không hợp lệ) ===
    translationGuide.put("invalid_left", "Không rẽ trái");
    translationGuide.put("invalid_right", "Không rẽ phải");
    translationGuide.put("invalid_slight_left", "Không rẽ chếch trái");
    translationGuide.put("invalid_slight_right", "Không rẽ chếch phải");
    translationGuide.put("invalid_straight", "Không đi thẳng");
    translationGuide.put("invalid_uturn", "Không quay đầu");
  }

  public static String getGuideFromInstruction(String type, String modifier, Double distanceInMeters) {
    StringBuilder keyBuilder = new StringBuilder();
    if (type != null && !type.trim().isEmpty()) {
      keyBuilder.append(type.trim());
    }
    if (modifier != null && !modifier.trim().isEmpty()) {
      if (keyBuilder.length() > 0) {
        keyBuilder.append("_");
      }
      keyBuilder.append(modifier.trim());
    }
    String key = keyBuilder.toString().replace(" ", "_");

    if (key.isEmpty()) {
      Log.e(TAG, "No translation found for instruction");
      return "";
    }

    String guideText = translationGuide.getOrDefault(key, "");

    if (distanceInMeters == null) {
      return guideText;
    }

    String distanceInstruction = distanceToInstruction(distanceInMeters);
    Log.d(TAG, "getGuideFromInstruction: key = " + key + ", distanceInstruction = " + distanceInstruction);
    return distanceInstruction + guideText;
  }

  @SuppressLint("DefaultLocale")
  public static String distanceToInstruction(double distanceInMeters) {
    if (distanceInMeters < 1000) {
      return (int) distanceInMeters + " mét nữa ";
    } else {
      double distanceInKilometers = distanceInMeters / 1000.0;
      return String.format(Locale.getDefault(), "%.1f ki lô mét nữa ", distanceInKilometers);
    }
  }
}
