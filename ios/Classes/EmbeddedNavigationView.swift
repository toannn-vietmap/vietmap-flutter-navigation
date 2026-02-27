import Flutter
import UIKit
import VietMap
import VietMapDirections
import VietMapCoreNavigation
import VietMapNavigation
import AVFoundation


private typealias RouteRequestSuccess = (([Route]) -> Void)
private typealias RouteRequestFailure = ((NSError) -> Void)

public class FlutterMapNavigationView : NavigationFactory, FlutterPlatformView
{
    let frame: CGRect
    let viewId: Int64
    let debouncer = Debouncer(delay: 0.5)
    let throttler = Throttler(minimumDelay: 1.0)
    let messenger: FlutterBinaryMessenger
    let channel: FlutterMethodChannel
    let eventChannel: FlutterEventChannel
    var markerId:Int = 0
    var navigationMapView: NavigationMapView! {
        didSet {
            oldValue?.removeFromSuperview()
            if let mapView = navigationMapView {
                configureMapView(mapView)
            }
        }
    }
    var routes: [Route]? {
        didSet {
            guard let routes = routes,
                  let current = routes.first else { navigationMapView?.removeRoutes(); return }
            navigationMapView?.showRoutes(routes)
            navigationMapView?.showWaypoints(current)
            
            // Auto-restore markers after showWaypoints (which may remove annotations)
            for (_, annotation) in listMarker {
                if let ann = annotation as? MLNAnnotation {
                    navigationMapView?.addAnnotation(ann)
                }
            }
        }
    }
    var currentLocation: CLLocation?
    var routeController: RouteController?
    var arguments: NSDictionary?
    var wayPoints = [Waypoint]()
    var routeResponse: Route?
    var selectedRouteIndex = 0
    var routeOptions: NavigationRouteOptions?
    var locationManager = CLLocationManager()
    var coordinates: [CLLocationCoordinate2D]?
    var isClickOnRoute:Bool=false
    var dataCustomImage: Data?
    var markerWidth: Int?
    var markerHeight: Int?
    var listMarker = [Int : Any]()
    var markerImageData = [Int : (data: Data, width: Int?, height: Int?)]()
    
    // MARK: - Voice Navigation Properties
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var isMuted: Bool = false
    private var currentStepIndex: Int = -1
    private var lastAnnouncedDistanceThreshold: Double = Double.greatestFiniteMagnitude
    private var hasAnnouncedStepEntry: Bool = false
    
    /// Threshold for "turn now" announcement (meters)
    private let endStepThreshold: Double = 30.0
    // MARK: - Handle Flutter method
    init(messenger: FlutterBinaryMessenger, frame: CGRect, viewId: Int64, args: Any?)
    {
        self.frame = frame
        self.viewId = viewId
        self.arguments = args as! NSDictionary?
        
        self.messenger = messenger
        self.channel = FlutterMethodChannel(name: "navigation_plugin/\(viewId)", binaryMessenger: messenger)
        self.eventChannel = FlutterEventChannel(name: "navigation_plugin/\(viewId)/events", binaryMessenger: messenger)
        
        super.init()
        
        self.eventChannel.setStreamHandler(self)
//        self.navigationMapView.logoView.isHidden = false
        self.channel.setMethodCallHandler { [weak self](call, result) in
            
            guard let strongSelf = self else { return }
            
            let arguments = call.arguments as? NSDictionary
            
            if(call.method == "getPlatformVersion")
            {
                result("iOS " + UIDevice.current.systemVersion)
            }
            else if(call.method == "buildRoute")
            {
                strongSelf.buildRoute(arguments: arguments, flutterResult: result)
            }
            else if(call.method == "clearRoute")
            {
                strongSelf.clearRoute(arguments: arguments, result: result)
            }
            else if(call.method == "getDistanceRemaining")
            {
                result(strongSelf._distanceRemaining ?? 0.0)
            }
            else if(call.method == "getDurationRemaining")
            {
                result(strongSelf._durationRemaining ?? 0.0)
            }
            else if(call.method == "finishNavigation")
            { 
                //                strongSelf.endNavigation(result: result)
                strongSelf.cancelNavigation()
            }
            else if(call.method == "moveCamera"){
                guard let arguments = call.arguments as? [String: Any] else { return }
                let latitude = arguments["latitude"] as? Double
                let longitude = arguments["longitude"] as? Double
                if(latitude != nil && longitude != nil)
                {
                    strongSelf.moveCameraToCoordinates(latitude: latitude!, longitude: longitude!)
                    
                    strongSelf.navigationMapView.tracksUserCourse = false
                    
                    strongSelf.navigationMapView.showsUserLocation = false
                }
            }
            else if (call.method == "animateCamera"){
                guard let arguments = call.arguments as? [String: Any] else { return }
                let latitude = arguments["latitude"] as? Double
                let longitude = arguments["longitude"] as? Double
                let zoom = arguments["zoom"] as? Double
                let bearing = arguments["bearing"] as? Double
                let tilt = arguments["tilt"] as? Double
                let altitude = self?.altitudeFromZoomLevel(zoom)
                if(latitude != nil && longitude != nil   )
                {
                    let camera = MLNMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: latitude!, longitude: longitude!), acrossDistance:  altitude ?? 250, pitch: tilt ?? 0, heading: bearing ?? 0)
                    
                    strongSelf.navigationMapView.setCamera(camera, withDuration: 1, animationTimingFunction: nil)
                    strongSelf.navigationMapView.tracksUserCourse = false
                     
                    
                    strongSelf.navigationMapView.showsUserLocation = false
//                    strongSelf.navigationMapView.setOverheadCameraView(from: strongSelf._wayPoints.first!.coordinate, along: strongSelf.coordinates ?? [], for: strongSelf.overheadInsets)
                }
            } 
            else if(call.method == "endNavigation")
            {
                strongSelf.endNavigationEmbedded(result: result)
            }
            else if(call.method == "startFreeDrive")
            {
                //                strongSelf.startEmbeddedFreeDrive(arguments: arguments, result: result)
            }
            else if(call.method == "startNavigation")
            {
                UIApplication.shared.isIdleTimerDisabled = true
                strongSelf.startNavigationEmbedded(result: result)
            }
            else if(call.method == "queryRenderedFeatures")
            {
                
                guard let arguments = call.arguments as? [String: Any] else { return }
                var styleLayerIdentifiers: Set<String>?
                if let layerIds = arguments["layerIds"] as? [String] {
                    if(!layerIds.isEmpty){
                        styleLayerIdentifiers = Set<String>(layerIds)
                    }
                }
                var filterExpression: NSPredicate?
                if let filter = arguments["filter"] as? [Any] {
                    filterExpression = NSPredicate(mglJSONObject: filter)
                }
                var reply = [String: NSObject]()
                var features: [MLNFeature] = []
                if let x = arguments["x"] as? Double, let y = arguments["y"] as? Double {
                    features = self!.navigationMapView.visibleFeatures(
                        at: CGPoint(x: x, y: y),
                        styleLayerIdentifiers: styleLayerIdentifiers,
                        predicate: filterExpression
                    )
                }
                if let top = arguments["top"] as? Double,
                   let bottom = arguments["bottom"] as? Double,
                   let left = arguments["left"] as? Double,
                   let right = arguments["right"] as? Double
                {
                    var width = right - left
                    var height = bottom - top
                    features = self!.navigationMapView.visibleFeatures(in: CGRect(x: left, y: top, width: width, height: height), styleLayerIdentifiers: styleLayerIdentifiers, predicate: filterExpression)
                }
                var featuresJson = [String]()
                for feature in features {
                    let dictionary = feature.geoJSONDictionary()
                    let geometry = dictionary["geometry"] as? [String:Any]
                    if((geometry?["type"] as? String) == "Point")
                    {
                        if let theJSONData = try? JSONSerialization.data(
                            withJSONObject: dictionary,
                            options: []
                        ),
                            let theJSONText = String(data: theJSONData, encoding: .utf8)
                        {
                            featuresJson.append(theJSONText)
                        }
                    }
                }
                reply["features"] = featuresJson as NSObject
                result(reply)
            }
            else if(call.method == "recenter")
            {
                //used to recenter map from user action during navigation
                strongSelf.navigationMapView.recenterMap()
                
                strongSelf.navigationMapView.setCenter(CLLocationCoordinate2D(latitude: (strongSelf.currentLocation?.coordinate.latitude)!, longitude: (strongSelf.currentLocation?.coordinate.longitude)!), zoomLevel: self!._zoom, animated: true)
                
                strongSelf.navigationMapView.tracksUserCourse = true
                
                strongSelf.navigationMapView.showsUserLocation = true
            }
            else if(call.method == "overview")
            {
                //used to recenter map from user action during navigation
                strongSelf.navigationMapView.setOverheadCameraView(from: strongSelf._wayPoints.first!.coordinate, along: strongSelf.coordinates ?? [], for: strongSelf.overheadInsets)
            }
            else if(call.method == "navigationCancelled")
            {
                UIApplication.shared.isIdleTimerDisabled = false
                strongSelf.cancelNavigation()
            }
            else if(call.method == "buildAndStartNavigation")
            {
                UIApplication.shared.isIdleTimerDisabled = true
                strongSelf.buildAndStartNavigation(arguments: arguments, flutterResult: result)
            }
            else if(call.method == "mute")
            {
                strongSelf.mute(arguments: arguments, result: result)
            }
            else if(call.method == "addMarkers")
            {
                strongSelf.addMarker(arguments: arguments, result: result)
            }
            else if(call.method == "removeMarkers"){
                strongSelf.removeMarkers(arguments: arguments, result: result)
            }
            else if(call.method == "removeAllMarkers"){
                strongSelf.removeAllMarkers(arguments: arguments, result: result)
            }
            else if(call.method == "changeNavigationIcon"){
                strongSelf.changeNavigationIcon(arguments: arguments, result: result)
            }
            else
            {
                result("method is not implemented");
            }
            
        }
    }
    
    public func view() -> UIView
    {
        setupMapView()
        return navigationMapView
    }
    // MARK: - Zoom level to altitude
    func altitudeFromZoomLevel(_ zoomLevel: Double?) -> Double {
        if(zoomLevel == nil ){ return 250}
        let maxZoom: Double = 21  // Maximum zoom level
        let minAltitude: Double = 100  // Minimum altitude in meters
        let maxAltitude: Double = 20000000  // Maximum altitude in meters (roughly Earth's circumference)
        
        // Reverse the zoom level (higher zoom = lower altitude)
        let reversedZoom = maxZoom - zoomLevel!
        
        // Calculate the altitude using an exponential function
        let altitude = minAltitude * pow(maxAltitude / minAltitude, reversedZoom / maxZoom)
        
        return altitude
    }
    // MARK: - configureMapView
    private func configureMapView(_ mapView: NavigationMapView) {
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.delegate = self
        mapView.navigationMapDelegate = self
        mapView.userTrackingMode = .follow
        mapView.logoView.isHidden = false
    }
    // MARK: - Setup MapView
    private func setupMapView()
    {
        navigationMapView = NavigationMapView(frame: frame,styleURL: URL(string: _url))
        navigationMapView.delegate = self
        if(self.arguments != nil)
        {
            parseFlutterArguments(arguments: arguments)
            var currentLocation: CLLocation!
            locationManager.requestWhenInUseAuthorization()
            if(CLLocationManager.authorizationStatus() == .authorizedWhenInUse ||
               CLLocationManager.authorizationStatus() == .authorizedAlways) {
                currentLocation = locationManager.location
                
            }
            let initialLatitude = arguments?["initialLatitude"] as? Double ?? currentLocation?.coordinate.latitude
            let initialLongitude = arguments?["initialLongitude"] as? Double ?? currentLocation?.coordinate.longitude
            if(initialLatitude != nil && initialLongitude != nil)
            {
                moveCameraToCoordinates(latitude: initialLatitude!, longitude: initialLongitude!)
            }
            
        }
        
        if _longPressDestinationEnabled
        {
            let longClick = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
            longClick.delegate = self
            navigationMapView?.addGestureRecognizer(longClick)
        }
        
        let onClick = UITapGestureRecognizer(target: self, action: #selector(handlePress(_:)))
        onClick.delegate = self
        navigationMapView?.addGestureRecognizer(onClick)
        
        let gestureRecognizers = navigationMapView.gestureRecognizers
        for gestureRecognizer in gestureRecognizers ?? [] where !(gestureRecognizer is UILongPressGestureRecognizer) && !(gestureRecognizer is UITapGestureRecognizer) {
            gestureRecognizer.addTarget(self, action: #selector(handlePanGesture(_:)))
        }
    }
    // MARK: - moveCameraToCoordinates
    func moveCameraToCoordinates(latitude: Double, longitude: Double) {
        navigationMapView.setCenter(CLLocationCoordinate2D(latitude: latitude, longitude: longitude), zoomLevel: self._zoom, animated: true)
    }
    
    fileprivate lazy var defaultSuccess: RouteRequestSuccess = { [weak self] (routes) in
        guard let strongSelf = self else { return }
        guard let current = routes.first else { return }
        strongSelf.routeResponse = current
        strongSelf.sendEvent(eventType: MapEventType.routeBuilt, data: encodeRoute(route: current))
        strongSelf.routes = routes
        strongSelf._routes = routes
        strongSelf._wayPoints = current.routeOptions.waypoints
        strongSelf.coordinates = current.coordinates
    }
    
    fileprivate lazy var defaultFailure: RouteRequestFailure = { [weak self] (error) in
        guard let strongSelf = self else { return }
        strongSelf._routes = nil //clear routes from the map
    }
    // MARK: - buildRoute
    func buildRoute(arguments: NSDictionary?, flutterResult: @escaping FlutterResult, startNavigation: Bool = false)
    {
        _wayPoints.removeAll()
        sendEvent(eventType: MapEventType.routeBuilding)
        
        guard let oWayPoints = arguments?["wayPoints"] as? NSDictionary else {return}
        guard let profile = arguments?["profile"] as? String else {return}
        
        let sortedWayPoints = oWayPoints.allValues.compactMap{ $0 as? NSDictionary }
            .sorted { (dict1,dict2) in
                let order1 = dict1["Order"] as? Int ?? Int.max
                let order2 = dict2["Order"] as? Int ?? Int.max
                return order1 < order2
            }
        
        for point in sortedWayPoints
        {
            //            let point = item.value as! NSDictionary
            guard point["Name"] is String else {return }
            guard let oLatitude = point["Latitude"] as? Double else {return}
            guard let oLongitude = point["Longitude"] as? Double else {return}
            _ = point["IsSilent"] as? Bool ?? false
            _ = point["Order"] as? Int
            let coordinate = CLLocationCoordinate2D(latitude: oLatitude, longitude: oLongitude)
            let waypoint = Waypoint(coordinate: coordinate)
            _wayPoints.append(waypoint)
        }
        
        parseFlutterArguments(arguments: arguments)
        
        var mode: MBDirectionsProfileIdentifier = .automobileAvoidingTraffic
        
        _navigationMode = profile
        
        if (_navigationMode == "cycling")
        {
            mode = .cycling
        }
        else if(_navigationMode == "driving-traffic")
        {
            mode = .automobileAvoidingTraffic
        }
        else if(_navigationMode == "walking")
        {
            mode = .walking
        }
        else if(_navigationMode == "motorcycle")
        {
            mode = .init("mapbox/motorcycle")
        }
        
        let routeOptions = NavigationRouteOptions(waypoints: _wayPoints, profileIdentifier: mode)
        routeOptions.shapeFormat = .polyline6
        
        if (_allowsUTurnAtWayPoints != nil)
        {
            routeOptions.allowsUTurnAtWaypoint = _allowsUTurnAtWayPoints!
        }
        
        routeOptions.distanceMeasurementSystem = _voiceUnits == "imperial" ? .imperial : .metric
        routeOptions.locale = Locale(identifier: _language)
        self.routeOptions = routeOptions
        
        // Generate the route object and draw it on the map
        _ = Directions.shared.calculate(routeOptions) { [weak self] (session, result, error) in
            guard let strongSelf = self else { return }
            if let response = result?.first {
                // Handle success case
                strongSelf.routes = result
                strongSelf._routes = result
                strongSelf._wayPoints = response.routeOptions.waypoints
                strongSelf.routeResponse = response
                strongSelf.coordinates = response.coordinates
                strongSelf.navigationMapView.setOverheadCameraView(from: strongSelf._wayPoints.first!.coordinate, along: response.coordinates!, for: strongSelf.overheadInsets)
                strongSelf.sendEvent(eventType: MapEventType.routeBuilt, data: encodeRoute(route: response))
                flutterResult(true)
                if startNavigation {
                    strongSelf.startNavigationEmbedded(result: flutterResult)
                }
            } else {
                // Handle failure case
                flutterResult(false)
                strongSelf.sendEvent(eventType: MapEventType.routeBuildFailed)
            }
        }
    }
    // MARK: - buildAndStartNavigation
    func buildAndStartNavigation(arguments: NSDictionary?, flutterResult: @escaping FlutterResult) {
        buildRoute(arguments: arguments, flutterResult: flutterResult, startNavigation: true)
    }
    
    @objc var overheadInsets: UIEdgeInsets {
        return UIEdgeInsets(top: 20, left: 20, bottom: 70, right: 20)
    }
    
    func clearRoute(arguments: NSDictionary?, result: @escaping FlutterResult) {
        if routeResponse == nil
        {
            return
        }
        navigationMapView.removeRoutes()
        navigationMapView.removeWaypoints()
        _wayPoints.removeAll()
        sendEvent(eventType: MapEventType.navigationCancelled)
        UIApplication.shared.isIdleTimerDisabled = false
    }
    // MARK: - endNavigationEmbedded
    func endNavigationEmbedded(result: FlutterResult?) {
        if (routeController != nil) {
            routeController?.endNavigation()
            navigationMapView.recenterMap()
            suspendNotifications()
            sendEvent(eventType: MapEventType.navigationCancelled)
            
            // Stop voice and reset state
            speechSynthesizer.stopSpeaking(at: .immediate)
            currentStepIndex = -1
            hasAnnouncedStepEntry = false
            lastAnnouncedDistanceThreshold = Double.greatestFiniteMagnitude
            deactivateAudioSession()
            
            UIApplication.shared.isIdleTimerDisabled = false
            if(result != nil)
            {
                result!(true)
            }
        }
    }
    // MARK: - startNavigationEmbedded
    func startNavigationEmbedded(result: @escaping FlutterResult) {
        isEmbeddedNavigation = true
        guard let route = self.routes?.first else {
            result(false)
            return
        }
        
        // Initialize voice navigation state
        currentStepIndex = -1
        hasAnnouncedStepEntry = false
        lastAnnouncedDistanceThreshold = Double.greatestFiniteMagnitude
        configureAudioSession()
        
        routeController = RouteController(along: route, locationManager: self.getNavigationLocationManager(simulated: _simulateRoute))
        routeController?.delegate = self
        routeController?.reroutesProactively = true
        routeController?.resume()
        navigationMapView.recenterMap() 
        navigationMapView.showsUserLocation = true
        resumeNotifications()
        result(true)
    }
    // MARK: - startNavigationNewRoute
    func startNavigationNewRoute(route: Route) {
        isEmbeddedNavigation = true
        
        // Stop any ongoing speech and reset voice state for new route
        speechSynthesizer.stopSpeaking(at: .immediate)
        currentStepIndex = -1
        hasAnnouncedStepEntry = false
        lastAnnouncedDistanceThreshold = Double.greatestFiniteMagnitude
        
        routeController?.endNavigation()
        routeController = RouteController(along: route, locationManager: self.getNavigationLocationManager(simulated: _simulateRoute))
        routeController?.delegate = self
        routeController?.reroutesProactively = true
        routeController?.resume()
        navigationMapView.recenterMap()
        navigationMapView.showsUserLocation = true
    }
    
    func resumeNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(progressDidChange(_ :)), name: .routeControllerProgressDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(rerouted(_:)), name: .routeControllerDidReroute, object: nil)
    }
    
    // MARK: - add a marker
    func removeAllMarkers(arguments: NSDictionary?, result: @escaping FlutterResult){
        for(_,element) in listMarker{
            navigationMapView.removeAnnotation(element as! MLNAnnotation)
        }
        listMarker.removeAll()
        markerImageData.removeAll()
        result(true)
    }
    
    func removeMarkers(arguments: NSDictionary?, result: @escaping FlutterResult) {
        
        let data:[Int]? = arguments?["markerIds"] as? [Int]
        for( _,element) in data!.enumerated(){
            if(listMarker[(element )] != nil){
                navigationMapView.removeAnnotation(listMarker[(element )] as! MLNAnnotation )
                listMarker.removeValue(forKey:  (element ) )
                markerImageData.removeValue(forKey: (element))
            }
        }
        result(true)
    }
    
    // Function to resize the UIImage
    func resizeImage(image: UIImage, targetSize: CGSize) -> UIImage {
        let size = image.size

        let widthRatio  = targetSize.width  / size.width
        let heightRatio = targetSize.height / size.height

        // Determine the scale factor that preserves aspect ratio
        let scaleFactor = min(widthRatio, heightRatio)

        // Calculate the new size that preserves aspect ratio
        let scaledImageSize = CGSize(width: size.width * scaleFactor, height: size.height * scaleFactor)

        // Create a new context for the resized image
        UIGraphicsBeginImageContextWithOptions(scaledImageSize, false, 0.0)
        image.draw(in: CGRect(origin: .zero, size: scaledImageSize))
        let resizedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return resizedImage ?? image
    }
    
    func addMarker(arguments: NSDictionary?, result: @escaping FlutterResult) {
        let data = arguments?.allValues
        var listMarkerId = [Int]()
        for (_, element) in data!.enumerated() {
            let el: NSDictionary? = (element as? NSDictionary?) ?? nil
            let myFlutterData = (el?["imageBase64"]) as? String
            let myData = Data(base64Encoded:myFlutterData!)!
            let width = el?["width"] as? Int
            let height = el?["height"] as? Int
            let markerImage = UIImage(data: myData)
            var resizedImage : UIImage? = nil
            if(width != nil && height != nil){
                resizedImage = resizeImage(image: markerImage!, targetSize: CGSize(width: width!, height: height!))
            }
            else{
                resizedImage = markerImage
            }
            
            // Create a custom MLNPointAnnotation
            let customMarker = MLNPointAnnotation()
            customMarker.coordinate = CLLocationCoordinate2D(latitude: el!["latitude"]! as! CLLocationDegrees, longitude: el!["longitude"] as! CLLocationDegrees)
            
            customMarker.title = el!["title"] as? String
            customMarker.subtitle = el!["snippet"] as? String
            
            // Store marker and its image data with current markerId
            listMarker.updateValue(customMarker, forKey: markerId)
            markerImageData.updateValue((data: myData, width: width, height: height), forKey: markerId)
            
            // Add the annotation to the map
            navigationMapView.addAnnotation(customMarker)
            listMarkerId.append(markerId)
            markerId+=1
        }
        result(listMarkerId)
    }
    
    // MARK: - Change Navigation Icon
    func changeNavigationIcon(arguments: NSDictionary?, result: @escaping FlutterResult) {
        guard let mapView = navigationMapView else {
            result(FlutterError(code: "MAP_NOT_READY", message: "NavigationMapView is not initialized yet", details: nil))
            return
        }
        
        guard let imageBase64 = arguments?["imageBase64"] as? String,
              !imageBase64.isEmpty,
              let imageData = Data(base64Encoded: imageBase64),
              let image = UIImage(data: imageData) else {
            result(FlutterError(code: "INVALID_IMAGE", message: "Cannot decode image from base64", details: nil))
            return
        }
        
        let width = max(1, min(arguments?["width"] as? Int ?? 60, 200))
        let height = max(1, min(arguments?["height"] as? Int ?? 60, 200))
        let size = CGSize(width: width, height: height)
        
        let resizedImage = resizeImage(image: image, targetSize: size)
        let customCourseView = CustomNavigationCourseView(image: resizedImage, size: size)
        mapView.userCourseView = customCourseView
        
        result(true)
    }
    
//    func snapLocationToRoute(){
//        let options = SnapToRouteOptions(route: routeController!.routeProgress.route, location: currentLocation!, distance: 50)
//        let snappedCoordinate = navigationMapView.mapView.mapboxMap.coordinate(for: currentLocation!.coordinate)
//        let snappedLocation = CLLocation(latitude: snappedCoordinate.latitude, longitude: snappedCoordinate.longitude)
//        routeController?.locationManager.updateLocation(snappedLocation)
//    }
    func suspendNotifications() {
        NotificationCenter.default.removeObserver(self, name: .routeControllerProgressDidChange, object: nil)
        NotificationCenter.default.removeObserver(self, name: .routeControllerWillReroute, object: nil)
    }
    // MARK: - onProgressChange
    @objc func progressDidChange(_ notification: NSNotification) { 
        guard let userInfo = notification.userInfo,
              let routeProgress = userInfo[RouteControllerNotificationUserInfoKey.routeProgressKey] as? RouteProgress,
              let location = userInfo[RouteControllerNotificationUserInfoKey.locationKey] as? CLLocation else {
            return
        }
        currentLocation = location
        let rawLocation = userInfo[RouteControllerNotificationUserInfoKey.rawLocationKey] as? CLLocation ?? location
        // Update the user puck
        let camera = MLNMapCamera(lookingAtCenter: location.coordinate, altitude: 250, pitch: 60, heading: location.course) 
        
        // Add maneuver arrow
        if routeProgress.currentLegProgress.followOnStep != nil {
            navigationMapView.addArrow(route: routeProgress.route, legIndex: routeProgress.legIndex, stepIndex: routeProgress.currentLegProgress.stepIndex + 1)
        } else {
            navigationMapView.removeArrow()
        }
        navigationMapView.updateCourseTracking(location: location, camera: camera, animated: false)
        _distanceRemaining = routeProgress.distanceRemaining
        _durationRemaining = routeProgress.durationRemaining
        sendEvent(eventType: MapEventType.navigationRunning)
        let routeProgressData = encodeRouteProgress(routeProgress: routeProgress,location:location,rawLocation:rawLocation)
        sendEvent(eventType: MapEventType.progressChange, data: routeProgressData)
        
        // Handle voice announcements
        handleVoiceAnnouncement(routeProgress: routeProgress)
    }
    
    // MARK: - reroute
    @objc func rerouted(_ notification: NSNotification) {
        guard let route = routeController?.routeProgress.route else { return }
        self.navigationMapView.showRoutes([route])
        self.navigationMapView.tracksUserCourse = true
        self.navigationMapView.recenterMap()
        if let userInfo = notification.object as? RouteController,
           let coordinate = userInfo.locationManager.location?.coordinate {
            sendEvent(eventType: MapEventType.userOffRoute, data: encodeLocation(location: coordinate))
        }
    }
    
    // MARK: - cancelNavigation
    func cancelNavigation() {
        isEmbeddedNavigation = false
        routeController?.endNavigation()
        navigationMapView.recenterMap()
        suspendNotifications()
        UIApplication.shared.isIdleTimerDisabled = false
        
        // Stop voice and reset state
        speechSynthesizer.stopSpeaking(at: .immediate)
        currentStepIndex = -1
        hasAnnouncedStepEntry = false
        lastAnnouncedDistanceThreshold = Double.greatestFiniteMagnitude
        deactivateAudioSession()
        
        sendEvent(eventType: MapEventType.navigationCancelled)
    }
    
    // MARK: - mute
    func mute(arguments: NSDictionary?, result: @escaping FlutterResult) {
        guard let muted = arguments?["isMute"] as? Bool else { return }
        isMuted = muted
        NavigationSettings.shared.voiceMuted = muted
        
        // Stop any ongoing speech if muted
        if muted {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        result(true)
    }
    
    // MARK: - Voice Announcement Handling
    
    /// Configure audio session for voice playback
    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
            try session.setActive(true)
        } catch {
            print("[VietMapVoice] Audio session error: \(error)")
        }
    }
    
    /// Handle voice announcement based on route progress
    private func handleVoiceAnnouncement(routeProgress: RouteProgress) {
        guard !isMuted else { return }
        
        let currentStep = routeProgress.currentLegProgress.currentStep
        let stepIndex = routeProgress.currentLegProgress.stepIndex
        let distanceRemaining = routeProgress.currentLegProgress.currentStepProgress.distanceRemaining
        
        // Detect step change - reset flags
        if stepIndex != currentStepIndex {
            currentStepIndex = stepIndex
            hasAnnouncedStepEntry = false
            lastAnnouncedDistanceThreshold = Double.greatestFiniteMagnitude
        }
        
        
        // Announcement 1: Step entry (with distance) - announce once when entering a new step
        if !hasAnnouncedStepEntry {
            hasAnnouncedStepEntry = true
            
            let announcement = buildAnnouncementText(
                step: currentStep,
                distanceRemaining: distanceRemaining,
                includeDistance: true
            )
            
            if !announcement.isEmpty {
                speakAnnouncement(announcement)
            }
            return
        }
        
        // Announcement 2: Turn now (no distance) - announce once when near maneuver
        if distanceRemaining <= endStepThreshold && lastAnnouncedDistanceThreshold > endStepThreshold {
            lastAnnouncedDistanceThreshold = distanceRemaining
            
            let announcement = buildAnnouncementText(
                step: currentStep,
                distanceRemaining: distanceRemaining,
                includeDistance: false
            )
            
            if !announcement.isEmpty {
                speakAnnouncement(announcement)
            }
        }
    }
    
    /// Build announcement text from step information
    private func buildAnnouncementText(step: RouteStep, distanceRemaining: Double, includeDistance: Bool) -> String {
        // Get maneuver type and direction using KVC since properties might not be directly accessible
        let primaryInstruction = step.instructionsDisplayedAlongStep?.first?.primaryInstruction
        let maneuverType = primaryInstruction?.maneuverType
        let maneuverDirection = primaryInstruction?.maneuverDirection
        
        // Determine distance to include in announcement
        let distance: Double? = includeDistance ? distanceRemaining : nil
        
        // Get base instruction text
        var announcement = VoiceTranslation.getGuideFromInstruction(
            type: maneuverType?.description,
            modifier: maneuverDirection?.description,
            distanceInMeters: distance
        )
        
        // If empty, return empty (no fallback for now)
        if announcement.isEmpty {
            print("[VietMapVoice] No translation for type: \(String(describing: maneuverType?.description)), modifier: \(String(describing: maneuverDirection?.description))")
            return ""
        }
        
        // Append street name (except for "arrive" instructions)
        let isArrival = maneuverType?.description.lowercased().contains("arrive")
        if !(isArrival ?? false) {
            if let streetName = primaryInstruction?.text, !streetName.isEmpty {
                announcement += streetName
            }
        }
        
        return announcement
    }
    
    /// Speak the announcement using AVSpeechSynthesizer
    private func speakAnnouncement(_ text: String) {
        // Configure audio session before speaking
        configureAudioSession()
        
        // Stop any ongoing speech
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: _language.isEmpty ? "vi-VN" : _language)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = 1.0
        utterance.preUtteranceDelay = 0.0  // Bỏ delay trước khi nói
        utterance.postUtteranceDelay = 0.0 // Bỏ delay sau khi nói
        utterance.rate = 0.55 // Tăng tốc độ nói (default ~0.5, max: 1.0)
        utterance.volume = 1.0
        
        speechSynthesizer.speak(utterance)
    }
    
    /// Deactivate audio session when navigation ends to allow other apps to resume audio
    private func deactivateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            print("[VietMapVoice] Audio session deactivation error: \(error)")
        }
    }
}

// MARK: - NavigationMapViewDelegate
extension FlutterMapNavigationView : NavigationMapViewDelegate {
    public func navigationMapView(_ mapView: NavigationMapView, didSelect route: Route) {
        isClickOnRoute = true
        guard let routes = routes else { return }
        guard let index = routes.firstIndex(where: { $0 == route }) else { return }
        self.routes!.remove(at: index)
        self.routes!.insert(route, at: 0)
        self._routes!.remove(at: index)
        self._routes!.insert(route, at: 0)
        if isEmbeddedNavigation {
            self.startNavigationNewRoute(route: route)
        }
        
        sendEvent(eventType: MapEventType.onNewRouteSelected, data: encodeRoute(route: route))
    }
}

extension FlutterMapNavigationView : MLNMapViewDelegate {
    public func mapViewDidFinishLoadingMap(_ mapView: MLNMapView) {
        sendEvent(eventType: MapEventType.mapReady)
    }
    
    public func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool) {
        sendEvent(eventType: MapEventType.onMapRendered)
    }
    
    public func mapView(_ mapView: MLNMapView, imageFor annotation: MLNAnnotation) -> MLNAnnotationImage? {
        // Find the markerId for this annotation
        var foundMarkerId: Int? = nil
        for (id, marker) in listMarker {
            if let markerAnnotation = marker as? MLNAnnotation,
               markerAnnotation.coordinate.latitude == annotation.coordinate.latitude,
               markerAnnotation.coordinate.longitude == annotation.coordinate.longitude {
                foundMarkerId = id
                break
            }
        }
        
        // Get image data for this specific marker
        guard let markerId = foundMarkerId,
              let imageInfo = markerImageData[markerId] else {
            return nil
        }
        
        guard let img = UIImage(data: imageInfo.data) else { return nil }
        
        var image: UIImage? = nil
        if let width = imageInfo.width, let height = imageInfo.height {
            image = resizeImage(image: img, targetSize: CGSize(width: width, height: height))
        } else {
            image = img
        }
        
        guard let finalImage = image else { return nil }
        
        // Use unique reuseIdentifier per marker to prevent image caching issues
        let annotationImage = MLNAnnotationImage(image: finalImage, reuseIdentifier: "customAnnotation\(markerId)")
        return annotationImage
    }
    
    public func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool {
        for(markerId,element) in listMarker{
            if((element as! MLNAnnotation).hash == annotation.hash){
                let mk:String = "{'markerId':\(markerId)}"
                sendEvent(eventType: MapEventType.markerClicked,data:mk)
                return false
            }
        }
        return true
        
    }
    public  func mapView(_ mapView: MLNMapView, leftCalloutAccessoryViewFor annotation: MLNAnnotation) -> UIView? {
        
        let imageView = UIImageView(image: UIImage(named: "leftAccessoryImage"))
        
        return imageView
        
    }
    
    
    
    public  func mapView(_ mapView: MLNMapView, rightCalloutAccessoryViewFor annotation: MLNAnnotation) -> UIView? {
        
        let button = UIButton(type: .detailDisclosure)
        
        return button
        
    }
    
    
    
    public func mapView(_ mapView: MLNMapView, fillColorForPolygonAnnotation annotation: MLNPolygon) -> UIColor {
        
        return UIColor.red.withAlphaComponent(0.5)
        
    }
}
// MARK: - UIGestureRecognizerDelegate
extension FlutterMapNavigationView : UIGestureRecognizerDelegate {
    
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
    
    @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let location = navigationMapView.convert(gesture.location(in: navigationMapView), toCoordinateFrom: navigationMapView)
        
        let screenPosition = gesture.location(in: navigationMapView)
        sendEvent(eventType: MapEventType.onMapClick, data: encodeClickPosition(location: location,position: screenPosition))
    }
    
    @objc func handlePress(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        //        if(isClickOnRoute){
        //            isClickOnRoute = false
        //            return
        //        }
        let location = navigationMapView.convert(gesture.location(in: navigationMapView), toCoordinateFrom: navigationMapView)
        let screenPosition = gesture.location(in: navigationMapView)
        sendEvent(eventType: MapEventType.onMapClick, data: encodeClickPosition(location: location,position: screenPosition))
    }
    @objc public func mapViewRegionIsChanging(_ mapView: MLNMapView) {
        navigationMapView.updateCourseTracking(location: currentLocation, animated: false) 
//        throttler.throttle {
//            print("Map is changinggggg")
//            self.sendEvent(eventType: MapEventType.onMapMove)
//        }
//        debouncer.debounce {
//            print("Map is changed")
//            self.sendEvent(eventType: MapEventType.onMapMoveEnd)
//        }
        
    }
    
    @objc func handlePanGesture(_ gestureRecognizer: UIPanGestureRecognizer) {
        if gestureRecognizer.state == .began {
        
        } else if gestureRecognizer.state == .changed {
            navigationMapView.updateCourseTracking(location: currentLocation, animated: true)
            sendEvent(eventType: MapEventType.onMapMove)
        } else if gestureRecognizer.state == .ended {
            sendEvent(eventType: MapEventType.onMapMoveEnd)
        }
    }
    
    // MARK: - requestRoute
    func requestRoute(destination: CLLocationCoordinate2D) {
        sendEvent(eventType: MapEventType.routeBuilding)
        
        guard let userLocation = navigationMapView.userLocation?.location else { return }
        let location = CLLocation(latitude: userLocation.coordinate.latitude,
                                  longitude: userLocation.coordinate.longitude)
        let userWaypoint = Waypoint(location: location, name: "Vị trí của bạn")
        let destinationWaypoint = Waypoint(coordinate: destination, name: "Điểm đến của bạn")
        
        let routeOptions = NavigationRouteOptions(waypoints: [userWaypoint, destinationWaypoint])
        routeOptions.shapeFormat = .polyline6
        
        
        routeOptions.locale = Locale(identifier: "vi")
        requestRoute(with: routeOptions, success: defaultSuccess, failure: defaultFailure)
    }
    
    fileprivate func requestRoute(with options: RouteOptions, success: @escaping RouteRequestSuccess, failure: RouteRequestFailure?) {
        let handler: Directions.RouteCompletionHandler = {(waypoints, potentialRoutes, potentialError) in
            if let error = potentialError, let fail = failure { return fail(error) }
            guard let routes = potentialRoutes else { return }
            return success(routes)
        }
        let apiUrl = Directions.shared.url(forCalculating: options)
        Directions.shared.calculate(options, completionHandler: handler)
    }
}

// MARK: - RouteControllerDelegate
extension FlutterMapNavigationView: RouteControllerDelegate {
    public func routeController(_ routeController: RouteController, didArriveAt waypoint: Waypoint) -> Bool {
        UIApplication.shared.isIdleTimerDisabled = false
        sendEvent(eventType: MapEventType.onArrival)
        return true
    }
    
//    public override func navigationViewControllerDidDismiss(_ navigationViewController: NavigationViewController, byCanceling canceled: Bool) {
//        if(canceled)
//        {
//            UIApplication.shared.isIdleTimerDisabled = false
//            sendEvent(eventType: MapEventType.navigationCancelled)
//            sendEvent(eventType: MapEventType.navigationFinished)
//        }
//    }
}

extension UIColor {
    convenience init(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0
        Scanner(string: hexSanitized).scanHexInt64(&rgb)

        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(rgb & 0x0000FF) / 255.0

        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}

// MARK: - Custom Navigation Course View
public class CustomNavigationCourseView: UIView, UserCourseView {
    private let imageView: UIImageView
    
    public init(image: UIImage, size: CGSize) {
        self.imageView = UIImageView(image: image)
        super.init(frame: CGRect(origin: .zero, size: size))
        
        imageView.contentMode = .scaleAspectFit
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backgroundColor = .clear
        addSubview(imageView)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public func update(location: CLLocation, pitch: CGFloat, direction: CLLocationDegrees, animated: Bool, tracksUserCourse: Bool) {
        let duration: TimeInterval = animated ? 1 : 0
        
        // Guard against invalid course (-1 means no course data)
        let courseValue = location.course >= 0 ? location.course : direction
        
        UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, .curveLinear], animations: {
            let angle = tracksUserCourse ? 0 : CLLocationDegrees(direction - courseValue)
            self.imageView.layer.setAffineTransform(CGAffineTransform.identity.rotated(by: -CGFloat(angle.toRadians())))
            
            var transform = CATransform3DRotate(CATransform3DIdentity, CGFloat(CLLocationDegrees(pitch).toRadians()), 1.0, 0, 0)
            transform = CATransform3DScale(transform, tracksUserCourse ? 1 : 0.5, tracksUserCourse ? 1 : 0.5, 1)
            transform.m34 = -1.0 / 1000
            self.layer.sublayerTransform = transform
        }, completion: nil)
    }
}
