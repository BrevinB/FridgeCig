package co.brevinb.fridgecig.ui.guide

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import co.brevinb.fridgecig.guide.GuideCandidate
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.Point

/** Free vector tiles from OpenStreetMap data; no API key. */
private const val STYLE_URL = "https://tiles.openfreemap.org/styles/liberty"
private const val PLACES = "fc-places"
private const val ME = "fc-me"

/**
 * The guide map: a pin per place, colored by verdict (faded when it's only the
 * chain's usual pour), and a blue dot for you.
 */
@Composable
fun GuideMap(
    places: List<GuideCandidate>,
    me: Pair<Double, Double>?,
    focus: Pair<Double, Double>?,
    modifier: Modifier = Modifier,
    zoom: Double = 14.0,
    onSelect: (GuideCandidate) -> Unit = {},
    onCameraIdle: (lat: Double, lng: Double, spanM: Double) -> Unit = { _, _, _ -> },
) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val mapView = remember {
        MapLibre.getInstance(context)
        MapView(context).apply { onCreate(null) }
    }
    var map by remember { mutableStateOf<MapLibreMap?>(null) }
    var style by remember { mutableStateOf<Style?>(null) }
    val currentPlaces by rememberUpdatedState(places)
    val select by rememberUpdatedState(onSelect)
    val idle by rememberUpdatedState(onCameraIdle)

    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> mapView.onStart()
                Lifecycle.Event.ON_RESUME -> mapView.onResume()
                Lifecycle.Event.ON_PAUSE -> mapView.onPause()
                Lifecycle.Event.ON_STOP -> mapView.onStop()
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        if (lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) mapView.onStart()
        if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) mapView.onResume()
        onDispose {
            lifecycle.removeObserver(observer)
            mapView.onPause(); mapView.onStop(); mapView.onDestroy()
        }
    }

    LaunchedEffect(mapView) {
        mapView.getMapAsync { m ->
            map = m
            m.uiSettings.isRotateGesturesEnabled = false
            m.uiSettings.isTiltGesturesEnabled = false
            m.setStyle(Style.Builder().fromUri(STYLE_URL)) { s ->
                s.addSource(GeoJsonSource(PLACES))
                s.addSource(GeoJsonSource(ME))
                s.addLayer(CircleLayer("$PLACES-layer", PLACES).withProperties(
                    PropertyFactory.circleRadius(8f),
                    PropertyFactory.circleColor(Expression.get("color")),
                    PropertyFactory.circleOpacity(Expression.get("opacity")),
                    PropertyFactory.circleStrokeColor("#FFFFFF"),
                    PropertyFactory.circleStrokeWidth(2f),
                ))
                s.addLayer(CircleLayer("$ME-layer", ME).withProperties(
                    PropertyFactory.circleRadius(7f),
                    PropertyFactory.circleColor("#007AFF"),
                    PropertyFactory.circleStrokeColor("#FFFFFF"),
                    PropertyFactory.circleStrokeWidth(3f),
                ))
                style = s
            }
            m.addOnMapClickListener { latLng ->
                val point = m.projection.toScreenLocation(latLng)
                val hit = m.queryRenderedFeatures(point, "$PLACES-layer").firstOrNull()
                val id = hit?.getStringProperty("id")
                currentPlaces.firstOrNull { it.id == id }?.let { select(it); true } ?: false
            }
            m.addOnCameraIdleListener {
                val target = m.cameraPosition.target ?: return@addOnCameraIdleListener
                val bounds = m.projection.visibleRegion.latLngBounds
                idle(target.latitude, target.longitude, bounds.latitudeSpan * 111_000)
            }
        }
    }

    LaunchedEffect(style, places) {
        val source = style?.getSourceAs<GeoJsonSource>(PLACES) ?: return@LaunchedEffect
        source.setGeoJson(FeatureCollection.fromFeatures(places.map { c ->
            val (verdict, fromChain) = c.verdict
            Feature.fromGeometry(Point.fromLngLat(c.longitude, c.latitude)).apply {
                addStringProperty("id", c.id)
                addStringProperty("color", String.format("#%06X", verdict.color and 0xFFFFFF))
                addNumberProperty("opacity", if (fromChain) 0.55 else 1.0)
            }
        }))
    }

    LaunchedEffect(style, me) {
        val source = style?.getSourceAs<GeoJsonSource>(ME) ?: return@LaunchedEffect
        source.setGeoJson(FeatureCollection.fromFeatures(listOfNotNull(me?.let { Feature.fromGeometry(Point.fromLngLat(it.second, it.first)) })))
    }

    LaunchedEffect(map, focus) {
        val m = map ?: return@LaunchedEffect
        val f = focus ?: return@LaunchedEffect
        m.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(f.first, f.second), zoom))
    }

    AndroidView({ mapView }, modifier)
}
