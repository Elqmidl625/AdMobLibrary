//
//  NativeAdView.swift
//  AdMobLibrary
//
//  SwiftUI wrapper cho Native Ads
//

import SwiftUI
import GoogleMobileAds

// MARK: - Native Ad Unit ID Load Plan
struct NativeAdUnitIDLoadPlan {
    private let adUnitIDs: [String]
    private var currentIndex = 0
    
    init(
        adUnitID: String?,
        highAdUnitID: String?,
        defaultAdUnitID: String
    ) {
        let fallbackAdUnitID = Self.normalized(adUnitID) ?? defaultAdUnitID
        
        if let highAdUnitID = Self.normalized(highAdUnitID),
           highAdUnitID != fallbackAdUnitID {
            self.adUnitIDs = [highAdUnitID, fallbackAdUnitID]
        } else {
            self.adUnitIDs = [fallbackAdUnitID]
        }
    }
    
    var currentAdUnitID: String {
        adUnitIDs[currentIndex]
    }
    
    var isLoadingHighPriorityAd: Bool {
        adUnitIDs.count > 1 && currentIndex == 0
    }
    
    mutating func advanceAfterFailure() -> String? {
        guard currentIndex + 1 < adUnitIDs.count else {
            return nil
        }
        
        currentIndex += 1
        return currentAdUnitID
    }
    
    private static func normalized(_ adUnitID: String?) -> String? {
        guard let adUnitID = adUnitID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !adUnitID.isEmpty else {
            return nil
        }
        
        return adUnitID
    }
}

// MARK: - Native Ad State
@MainActor
public class NativeAdState: NSObject, ObservableObject {
    @Published public var nativeAd: NativeAd?
    @Published public var isLoading = false
    @Published public var isLoaded = false
    @Published public var error: Error?
    
    /// Event callbacks
    public var events: NativeAdEvents?
    
    private var adLoader: AdLoader?
    private var adUnitID: String?
    private var highAdUnitID: String?
    private var loadPlan: NativeAdUnitIDLoadPlan?
    
    public override init() {
        super.init()
    }
    
    public init(events: NativeAdEvents? = nil) {
        self.events = events
        super.init()
    }
    
    /// Load Native Ad
    public func load(adUnitID: String? = nil, highAdUnitID: String? = nil) {
        self.adUnitID = adUnitID
        self.highAdUnitID = highAdUnitID
        
        guard !isLoading else { return }
        
        let loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: adUnitID,
            highAdUnitID: highAdUnitID,
            defaultAdUnitID: AdMobManager.shared.adUnitIDs.native
        )
        self.loadPlan = loadPlan
        isLoading = true
        error = nil
        loadCurrentNativeAd(adUnitID: loadPlan.currentAdUnitID)
    }
    
    private func loadCurrentNativeAd(adUnitID: String) {
        let priorityLabel = loadPlan?.isLoadingHighPriorityAd == true ? "high priority " : ""
        
        guard let rootViewController = AdMobManager.shared.getRootViewController() else {
            isLoading = false
            let err = NSError(domain: "AdMobLibrary", code: -2,
                          userInfo: [NSLocalizedDescriptionKey: "No root view controller"])
            error = err
            events?.onAdFailedToLoad?(err)
            return
        }
        
        print("🔄 Loading \(priorityLabel)native ad")
        
        adLoader = AdLoader(
            adUnitID: adUnitID,
            rootViewController: rootViewController,
            adTypes: [.native],
            options: nil
        )
        adLoader?.delegate = self
        adLoader?.load(AdMobManager.shared.createAdRequest())
    }
    
    /// Refresh ad
    public func refresh() {
        load(adUnitID: adUnitID, highAdUnitID: highAdUnitID)
    }
}

// MARK: - AdLoaderDelegate
extension NativeAdState: AdLoaderDelegate {
    nonisolated public func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        print("❌ Native ad failed to load: \(error.localizedDescription)")
        Task { @MainActor in
            if var loadPlan = self.loadPlan,
               let fallbackAdUnitID = loadPlan.advanceAfterFailure() {
                self.loadPlan = loadPlan
                print("⚠️ Native high priority ad failed, loading fallback native ad")
                self.loadCurrentNativeAd(adUnitID: fallbackAdUnitID)
                return
            }
            
            self.isLoading = false
            self.isLoaded = false
            self.error = error
            
            // Trigger event callback
            self.events?.onAdFailedToLoad?(error)
        }
    }
}

// MARK: - NativeAdLoaderDelegate
extension NativeAdState: NativeAdLoaderDelegate {
    nonisolated public func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        print("✅ Native ad loaded successfully")
        Task { @MainActor in
            self.isLoading = false
            self.isLoaded = true
            self.nativeAd = nativeAd
            nativeAd.delegate = self
            nativeAd.paidEventHandler = { adValue in
                AdMobPaidEventTracker.record(adValue: adValue, adFormat: "Native")
            }
            self.error = nil
            
            // Trigger event callback
            self.events?.onAdLoaded?(nativeAd)
        }
    }
}

// MARK: - NativeAdDelegate
extension NativeAdState: NativeAdDelegate {
    nonisolated public func nativeAdDidRecordImpression(_ nativeAd: NativeAd) {
        print("📊 Native ad recorded impression")
        Task { @MainActor in
            self.events?.onAdImpression?()
        }
    }
    
    nonisolated public func nativeAdDidRecordClick(_ nativeAd: NativeAd) {
        print("👆 Native ad recorded click")
        Task { @MainActor in
            self.events?.onAdClicked?()
        }
    }
    
    nonisolated public func nativeAdWillPresentScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad will present screen")
        Task { @MainActor in
            self.events?.onAdWillPresentScreen?()
        }
    }
    
    nonisolated public func nativeAdWillDismissScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad will dismiss screen")
        Task { @MainActor in
            self.events?.onAdWillDismissScreen?()
        }
    }
    
    nonisolated public func nativeAdDidDismissScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad did dismiss screen")
        Task { @MainActor in
            self.events?.onAdDidDismissScreen?()
        }
    }
}

// MARK: - Native Ad View (SwiftUI)
public struct NativeAdView: View {
    @StateObject private var adState: NativeAdState
    let adUnitID: String?
    let highAdUnitID: String?
    let customView: ((NativeAd) -> AnyView)?
    
    public init(
        adUnitID: String? = nil,
        highAdUnitID: String? = nil,
        customView: ((NativeAd) -> AnyView)? = nil,
        events: NativeAdEvents? = nil
    ) {
        self.adUnitID = adUnitID
        self.highAdUnitID = highAdUnitID
        self.customView = customView
        
        // Tạo state với events
        let state = NativeAdState(events: events)
        _adState = StateObject(wrappedValue: state)
    }
    
    public var body: some View {
        Group {
            if let nativeAd = adState.nativeAd {
                if let customView = customView {
                    customView(nativeAd)
                } else {
                    DefaultNativeAdView(nativeAd: nativeAd)
                }
            } else if adState.isLoading {
                ProgressView()
                    .frame(height: 120)
            } else if adState.error != nil {
                EmptyView()
            } else {
                Color.clear
                    .frame(height: 120)
            }
        }
        .onAppear {
            if !adState.isLoaded && !adState.isLoading {
                adState.load(adUnitID: adUnitID, highAdUnitID: highAdUnitID)
            }
        }
    }
    
    /// Refresh ad
    public func refresh() {
        adState.refresh()
    }
}

// MARK: - Default Native Ad View
struct DefaultNativeAdView: View {
    let nativeAd: NativeAd
    
    var body: some View {
        NativeAdViewRepresentable(nativeAd: nativeAd)
            .frame(minHeight: 120)
    }
}

// MARK: - Native Ad UIViewRepresentable
struct NativeAdViewRepresentable: UIViewRepresentable {
    let nativeAd: NativeAd
    
    func makeUIView(context: Context) -> NativeAdViewWrapper {
        let nativeAdView = NativeAdViewWrapper()
        return nativeAdView
    }
    
    func updateUIView(_ nativeAdView: NativeAdViewWrapper, context: Context) {
        nativeAdView.configure(with: nativeAd)
    }
}

// MARK: - Native Ad View Wrapper (UIKit)
class NativeAdViewWrapper: UIView {
    
    private let containerView = UIView()
    private let iconImageView = UIImageView()
    private let headlineLabel = UILabel()
    private let bodyLabel = UILabel()
    private let advertiserLabel = UILabel()
    private let callToActionButton = UIButton(type: .system)
    private let adBadge = UILabel()
    private var nativeAdView: NativeAdView_?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }
    
    private func setupViews() {
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
        clipsToBounds = true
        
        // Ad badge
        adBadge.text = "Ad"
        adBadge.font = .systemFont(ofSize: 10, weight: .semibold)
        adBadge.textColor = .white
        adBadge.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.9)
        adBadge.textAlignment = .center
        adBadge.layer.cornerRadius = 4
        adBadge.clipsToBounds = true
        adBadge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(adBadge)
        
        // Icon
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.layer.cornerRadius = 8
        iconImageView.clipsToBounds = true
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconImageView)
        
        // Headline
        headlineLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        headlineLabel.textColor = .label
        headlineLabel.numberOfLines = 2
        headlineLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headlineLabel)
        
        // Body
        bodyLabel.font = .systemFont(ofSize: 13)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.numberOfLines = 2
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bodyLabel)
        
        // Advertiser
        advertiserLabel.font = .systemFont(ofSize: 11)
        advertiserLabel.textColor = .tertiaryLabel
        advertiserLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(advertiserLabel)
        
        // CTA Button
        callToActionButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        callToActionButton.setTitleColor(.white, for: .normal)
        callToActionButton.backgroundColor = .systemBlue
        callToActionButton.layer.cornerRadius = 8
        callToActionButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(callToActionButton)
        
        NSLayoutConstraint.activate([
            // Ad badge
            adBadge.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            adBadge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            adBadge.widthAnchor.constraint(equalToConstant: 24),
            adBadge.heightAnchor.constraint(equalToConstant: 16),
            
            // Icon
            iconImageView.topAnchor.constraint(equalTo: adBadge.bottomAnchor, constant: 8),
            iconImageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            iconImageView.widthAnchor.constraint(equalToConstant: 48),
            iconImageView.heightAnchor.constraint(equalToConstant: 48),
            
            // Headline
            headlineLabel.topAnchor.constraint(equalTo: iconImageView.topAnchor),
            headlineLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 12),
            headlineLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            
            // Advertiser
            advertiserLabel.topAnchor.constraint(equalTo: headlineLabel.bottomAnchor, constant: 2),
            advertiserLabel.leadingAnchor.constraint(equalTo: headlineLabel.leadingAnchor),
            advertiserLabel.trailingAnchor.constraint(equalTo: headlineLabel.trailingAnchor),
            
            // Body
            bodyLabel.topAnchor.constraint(equalTo: iconImageView.bottomAnchor, constant: 8),
            bodyLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            bodyLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            
            // CTA Button
            callToActionButton.topAnchor.constraint(equalTo: bodyLabel.bottomAnchor, constant: 12),
            callToActionButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            callToActionButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            callToActionButton.heightAnchor.constraint(equalToConstant: 36),
            callToActionButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        ])
    }
    
    func configure(with nativeAd: NativeAd) {
        // Tạo GADNativeAdView
        if nativeAdView == nil {
            nativeAdView = NativeAdView_()
            nativeAdView?.translatesAutoresizingMaskIntoConstraints = false
            insertSubview(nativeAdView!, at: 0)
            
            NSLayoutConstraint.activate([
                nativeAdView!.topAnchor.constraint(equalTo: topAnchor),
                nativeAdView!.leadingAnchor.constraint(equalTo: leadingAnchor),
                nativeAdView!.trailingAnchor.constraint(equalTo: trailingAnchor),
                nativeAdView!.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
        }
        
        // Cấu hình các views
        nativeAdView?.nativeAd = nativeAd
        
        // Icon
        if let icon = nativeAd.icon?.image {
            iconImageView.image = icon
        }
        nativeAdView?.iconView = iconImageView
        
        // Headline
        headlineLabel.text = nativeAd.headline
        nativeAdView?.headlineView = headlineLabel
        
        // Body
        bodyLabel.text = nativeAd.body
        nativeAdView?.bodyView = bodyLabel
        
        // Advertiser
        advertiserLabel.text = nativeAd.advertiser
        nativeAdView?.advertiserView = advertiserLabel
        
        // CTA
        callToActionButton.setTitle(nativeAd.callToAction, for: .normal)
        nativeAdView?.callToActionView = callToActionButton
        callToActionButton.isUserInteractionEnabled = false
    }
}

// Type alias để tránh xung đột với SwiftUI NativeAdView
typealias NativeAdView_ = GoogleMobileAds.NativeAdView

// MARK: - Custom XIB Native Ad View (SwiftUI)
/// View hiển thị Native Ad với custom XIB layout
public struct CustomNativeAdView: View {
    @StateObject private var adLoader: NativeAdLoader
    let adUnitID: String?
    let highAdUnitID: String?
    let nibName: String
    let bundle: Bundle?
    
    /// Khởi tạo Native Ad View với custom XIB
    /// - Parameters:
    ///   - adUnitID: Ad Unit ID (mặc định sử dụng ID trong AdMobManager)
    ///   - highAdUnitID: Ad Unit ID ưu tiên cao. Nếu nil/rỗng thì chỉ load adUnitID.
    ///   - nibName: Tên file XIB chứa GADNativeAdView
    ///   - bundle: Bundle chứa XIB (mặc định là main bundle)
    ///   - events: Event callbacks cho Native Ad
    public init(
        adUnitID: String? = nil,
        highAdUnitID: String? = nil,
        nibName: String,
        bundle: Bundle? = nil,
        events: NativeAdEvents? = nil
    ) {
        self.adUnitID = adUnitID
        self.highAdUnitID = highAdUnitID
        self.nibName = nibName
        self.bundle = bundle
        
        // Tạo loader với events
        let loader = NativeAdLoader(events: events)
        _adLoader = StateObject(wrappedValue: loader)
    }
    
    public var body: some View {
        Group {
            if adLoader.isLoaded {
                CustomNibNativeAdContainer(
                    adLoader: adLoader,
                    nibName: nibName,
                    bundle: bundle
                )
            } else if adLoader.isLoading {
                ProgressView()
                    .frame(height: 120)
            } else if adLoader.error != nil {
                EmptyView()
            } else {
                Color.clear
                    .frame(height: 120)
            }
        }
        .onAppear {
            if !adLoader.isLoaded && !adLoader.isLoading {
                adLoader.load(adUnitID: adUnitID, highAdUnitID: highAdUnitID)
            }
        }
    }
    
    /// Refresh ad
    public func refresh() {
        adLoader.refresh()
    }
}

// MARK: - Custom NIB Native Ad Container (UIViewRepresentable)
struct CustomNibNativeAdContainer: UIViewRepresentable {
    @ObservedObject var adLoader: NativeAdLoader
    let nibName: String
    let bundle: Bundle?
    
    func makeUIView(context: Context) -> UIView {
        let containerView = UIView()
        containerView.backgroundColor = .clear
        return containerView
    }
    
    func updateUIView(_ containerView: UIView, context: Context) {
        // Chỉ hiển thị khi có ad và chưa có subview
        if adLoader.isLoaded && containerView.subviews.isEmpty {
            adLoader.displayAd(nibName: nibName, bundle: bundle, in: containerView)
        }
    }
}

// MARK: - Custom NIB Native Ad UIViewRepresentable
struct CustomNibNativeAdViewRepresentable: UIViewRepresentable {
    let nativeAd: NativeAd
    let nibName: String
    let bundle: Bundle?
    
    func makeUIView(context: Context) -> UIView {
        let containerView = UIView()
        containerView.backgroundColor = .clear
        return containerView
    }
    
    func updateUIView(_ containerView: UIView, context: Context) {
        // Xóa subviews cũ
        containerView.subviews.forEach { $0.removeFromSuperview() }
        
        // Load từ XIB
        let resolvedBundle = bundle ?? Bundle.main
        guard let nativeAdView = resolvedBundle.loadNibNamed(nibName, owner: nil, options: nil)?.first as? GoogleMobileAds.NativeAdView else {
            print("❌ Cannot load NativeAdView from XIB: \(nibName)")
            return
        }
        
        // Gán native ad
        nativeAdView.nativeAd = nativeAd
        
        // Bind dữ liệu vào các outlet (nếu có)
        bindAdData(nativeAd: nativeAd, to: nativeAdView)
        
        // Thêm vào container
        nativeAdView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(nativeAdView)
        
        NSLayoutConstraint.activate([
            nativeAdView.topAnchor.constraint(equalTo: containerView.topAnchor),
            nativeAdView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            nativeAdView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            nativeAdView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
    }
    
    private func bindAdData(nativeAd: NativeAd, to nativeAdView: GoogleMobileAds.NativeAdView) {
        // Headline
        if let headlineView = nativeAdView.headlineView as? UILabel {
            headlineView.text = nativeAd.headline
        }
        
        // Body
        if let bodyView = nativeAdView.bodyView as? UILabel {
            bodyView.text = nativeAd.body
        }
        
        // Icon
        if let iconView = nativeAdView.iconView as? UIImageView {
            iconView.image = nativeAd.icon?.image
        }
        
        // Call to action
        if let ctaView = nativeAdView.callToActionView as? UIButton {
            ctaView.setTitle(nativeAd.callToAction, for: .normal)
            ctaView.isUserInteractionEnabled = false
        } else if let ctaView = nativeAdView.callToActionView as? UILabel {
            ctaView.text = nativeAd.callToAction
        }
        
        // Advertiser
        if let advertiserView = nativeAdView.advertiserView as? UILabel {
            advertiserView.text = nativeAd.advertiser
        }
        
        // Store (rating)
        if let storeView = nativeAdView.storeView as? UILabel {
            storeView.text = nativeAd.store
        }
        
        // Price
        if let priceView = nativeAdView.priceView as? UILabel {
            priceView.text = nativeAd.price
        }
        
        // Star rating
        if let starRatingView = nativeAdView.starRatingView as? UIImageView,
           let starRating = nativeAd.starRating {
            starRatingView.image = imageForStarRating(starRating.doubleValue)
        }
        
        // Media view
        if let mediaView = nativeAdView.mediaView {
            mediaView.mediaContent = nativeAd.mediaContent
        }
    }
    
    private func imageForStarRating(_ rating: Double) -> UIImage? {
        // Tạo star rating image đơn giản
        let config = UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        let starFull = UIImage(systemName: "star.fill", withConfiguration: config)
        return starFull
    }
}

// MARK: - Native Ad Loader Helper (UIKit)
/// Helper class để load và hiển thị Native Ad với custom XIB trong UIKit
@MainActor
public final class NativeAdLoader: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    @Published public private(set) var nativeAd: NativeAd?
    @Published public private(set) var isLoading = false
    @Published public private(set) var isLoaded = false
    @Published public private(set) var error: Error?
    
    // MARK: - Event Callbacks
    /// Event callbacks cho Native Ads
    public var events: NativeAdEvents?
    
    // MARK: - Private Properties
    private var adLoader: AdLoader?
    private var adUnitID: String?
    private var highAdUnitID: String?
    private var loadPlan: NativeAdUnitIDLoadPlan?
    private weak var loadRootViewController: UIViewController?
    private var loadCompletion: ((Result<NativeAd, Error>) -> Void)?
    
    public override init() {
        super.init()
    }
    
    public init(events: NativeAdEvents? = nil) {
        self.events = events
        super.init()
    }
    
    // MARK: - Load Ad
    
    /// Load Native Ad
    /// - Parameters:
    ///   - adUnitID: Ad Unit ID
    ///   - highAdUnitID: Ad Unit ID ưu tiên cao. Nếu nil/rỗng thì chỉ load adUnitID.
    ///   - rootViewController: View controller để present
    ///   - completion: Callback khi load xong
    public func load(
        adUnitID: String? = nil,
        highAdUnitID: String? = nil,
        rootViewController: UIViewController? = nil,
        completion: ((Result<NativeAd, Error>) -> Void)? = nil
    ) {
        guard !isLoading else {
            print("⚠️ Native ad is already loading")
            return
        }
        
        let rootVC = rootViewController ?? AdMobManager.shared.getRootViewController()
        guard let rootVC = rootVC else {
            let error = NSError(domain: "AdMobLibrary", code: -2,
                              userInfo: [NSLocalizedDescriptionKey: "No root view controller"])
            completion?(.failure(error))
            return
        }
        
        let loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: adUnitID,
            highAdUnitID: highAdUnitID,
            defaultAdUnitID: AdMobManager.shared.adUnitIDs.native
        )
        self.adUnitID = adUnitID
        self.highAdUnitID = highAdUnitID
        self.loadPlan = loadPlan
        self.loadRootViewController = rootVC
        self.loadCompletion = completion
        isLoading = true
        error = nil
        loadCurrentNativeAd(adUnitID: loadPlan.currentAdUnitID, rootViewController: rootVC)
    }
    
    private func loadCurrentNativeAd(adUnitID: String, rootViewController: UIViewController) {
        let priorityLabel = loadPlan?.isLoadingHighPriorityAd == true ? "high priority " : ""
        print("🔄 Loading \(priorityLabel)native ad")
        
        adLoader = AdLoader(
            adUnitID: adUnitID,
            rootViewController: rootViewController,
            adTypes: [.native],
            options: nil
        )
        adLoader?.delegate = self
        adLoader?.load(AdMobManager.shared.createAdRequest())
    }
    
    /// Load Native Ad với async/await
    public func load(
        adUnitID: String? = nil,
        highAdUnitID: String? = nil,
        rootViewController: UIViewController? = nil
    ) async throws -> NativeAd {
        try await withCheckedThrowingContinuation { continuation in
            load(adUnitID: adUnitID, highAdUnitID: highAdUnitID, rootViewController: rootViewController) { result in
                switch result {
                case .success(let ad):
                    continuation.resume(returning: ad)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    /// Hiển thị Native Ad vào một GADNativeAdView từ XIB
    /// - Parameters:
    ///   - nibName: Tên file XIB
    ///   - bundle: Bundle chứa XIB
    ///   - containerView: View cha để chứa ad view
    /// - Returns: GADNativeAdView đã được cấu hình
    @discardableResult
    public func displayAd(
        nibName: String,
        bundle: Bundle? = nil,
        in containerView: UIView
    ) -> GoogleMobileAds.NativeAdView? {
        guard let nativeAd = nativeAd else {
            print("❌ No native ad loaded")
            return nil
        }
        
        let resolvedBundle = bundle ?? Bundle.main
        guard let nativeAdView = resolvedBundle.loadNibNamed(nibName, owner: nil, options: nil)?.first as? GoogleMobileAds.NativeAdView else {
            print("❌ Cannot load NativeAdView from XIB: \(nibName)")
            return nil
        }
        
        // Gán native ad
        nativeAdView.nativeAd = nativeAd
        
        // Bind dữ liệu
        bindAdData(to: nativeAdView)
        
        // Xóa subviews cũ trong container
        containerView.subviews.forEach { $0.removeFromSuperview() }
        
        // Thêm vào container
        nativeAdView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(nativeAdView)
        
        NSLayoutConstraint.activate([
            nativeAdView.topAnchor.constraint(equalTo: containerView.topAnchor),
            nativeAdView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            nativeAdView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            nativeAdView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        return nativeAdView
    }
    
    /// Bind dữ liệu ad vào GADNativeAdView
    public func bindAdData(to nativeAdView: GoogleMobileAds.NativeAdView) {
        guard let nativeAd = nativeAd else { return }
        
        // Headline
        if let headlineView = nativeAdView.headlineView as? UILabel {
            headlineView.text = nativeAd.headline
        }
        
        // Body
        if let bodyView = nativeAdView.bodyView as? UILabel {
            bodyView.text = nativeAd.body
        }
        
        // Icon
        if let iconView = nativeAdView.iconView as? UIImageView {
            iconView.image = nativeAd.icon?.image
        }
        
        // Call to action
        if let ctaView = nativeAdView.callToActionView as? UIButton {
            ctaView.setTitle(nativeAd.callToAction, for: .normal)
            ctaView.isUserInteractionEnabled = false
        } else if let ctaView = nativeAdView.callToActionView as? UILabel {
            ctaView.text = nativeAd.callToAction
        }
        
        // Advertiser
        if let advertiserView = nativeAdView.advertiserView as? UILabel {
            advertiserView.text = nativeAd.advertiser
        }
        
        // Store
        if let storeView = nativeAdView.storeView as? UILabel {
            storeView.text = nativeAd.store
        }
        
        // Price
        if let priceView = nativeAdView.priceView as? UILabel {
            priceView.text = nativeAd.price
        }
        
        // Media view
        if let mediaView = nativeAdView.mediaView {
            mediaView.mediaContent = nativeAd.mediaContent
        }
    }
    
    /// Refresh ad
    public func refresh(rootViewController: UIViewController? = nil) {
        load(
            adUnitID: adUnitID,
            highAdUnitID: highAdUnitID,
            rootViewController: rootViewController,
            completion: loadCompletion
        )
    }
}

// MARK: - NativeAdLoader Delegates
extension NativeAdLoader: AdLoaderDelegate {
    nonisolated public func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        print("❌ Native ad failed to load: \(error.localizedDescription)")
        Task { @MainActor in
            if var loadPlan = self.loadPlan,
               let fallbackAdUnitID = loadPlan.advanceAfterFailure(),
               let rootViewController = self.loadRootViewController ?? AdMobManager.shared.getRootViewController() {
                self.loadPlan = loadPlan
                print("⚠️ Native high priority ad failed, loading fallback native ad")
                self.loadCurrentNativeAd(adUnitID: fallbackAdUnitID, rootViewController: rootViewController)
                return
            }
            
            self.isLoading = false
            self.isLoaded = false
            self.error = error
            self.loadCompletion?(.failure(error))
            
            // Trigger event callback
            self.events?.onAdFailedToLoad?(error)
        }
    }
}

extension NativeAdLoader: NativeAdLoaderDelegate {
    nonisolated public func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        print("✅ Native ad loaded successfully")
        Task { @MainActor in
            self.isLoading = false
            self.isLoaded = true
            self.nativeAd = nativeAd
            nativeAd.delegate = self
            nativeAd.paidEventHandler = { adValue in
                AdMobPaidEventTracker.record(adValue: adValue, adFormat: "Native")
            }
            self.error = nil
            self.loadCompletion?(.success(nativeAd))
            
            // Trigger event callback
            self.events?.onAdLoaded?(nativeAd)
        }
    }
}

// MARK: - NativeAdLoader NativeAdDelegate
extension NativeAdLoader: NativeAdDelegate {
    nonisolated public func nativeAdDidRecordImpression(_ nativeAd: NativeAd) {
        print("📊 Native ad recorded impression")
        Task { @MainActor in
            self.events?.onAdImpression?()
        }
    }
    
    nonisolated public func nativeAdDidRecordClick(_ nativeAd: NativeAd) {
        print("👆 Native ad recorded click")
        Task { @MainActor in
            self.events?.onAdClicked?()
        }
    }
    
    nonisolated public func nativeAdWillPresentScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad will present screen")
        Task { @MainActor in
            self.events?.onAdWillPresentScreen?()
        }
    }
    
    nonisolated public func nativeAdWillDismissScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad will dismiss screen")
        Task { @MainActor in
            self.events?.onAdWillDismissScreen?()
        }
    }
    
    nonisolated public func nativeAdDidDismissScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad did dismiss screen")
        Task { @MainActor in
            self.events?.onAdDidDismissScreen?()
        }
    }
}

// MARK: - Native Ad Manager (Standalone)
@MainActor
public final class NativeAdManager: NSObject, ObservableObject {
    
    // MARK: - Singleton
    public static let shared = NativeAdManager()
    
    // MARK: - Published Properties
    @Published public private(set) var nativeAd: NativeAd?
    @Published public private(set) var isLoading = false
    @Published public private(set) var isLoaded = false
    @Published public private(set) var error: Error?
    
    // MARK: - Event Callbacks
    /// Event callbacks cho Native Ads
    public var events: NativeAdEvents?
    
    // MARK: - Private Properties
    private var adLoader: AdLoader?
    private var adUnitID: String?
    private var highAdUnitID: String?
    private var loadPlan: NativeAdUnitIDLoadPlan?
    private weak var loadRootViewController: UIViewController?
    
    private override init() {
        super.init()
    }
    
    // MARK: - Load Ad
    
    public func load(
        adUnitID: String? = nil,
        highAdUnitID: String? = nil,
        completion: ((Result<NativeAd, Error>) -> Void)? = nil
    ) {
        guard !isLoading else {
            print("⚠️ Native ad is already loading")
            return
        }
        
        guard let rootViewController = AdMobManager.shared.getRootViewController() else {
            let error = NSError(domain: "AdMobLibrary", code: -2,
                              userInfo: [NSLocalizedDescriptionKey: "No root view controller"])
            completion?(.failure(error))
            return
        }
        
        let loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: adUnitID,
            highAdUnitID: highAdUnitID,
            defaultAdUnitID: AdMobManager.shared.adUnitIDs.native
        )
        self.adUnitID = adUnitID
        self.highAdUnitID = highAdUnitID
        self.loadPlan = loadPlan
        self.loadRootViewController = rootViewController
        isLoading = true
        error = nil
        
        // Store completion handler
        objc_setAssociatedObject(self, "completion", completion, .OBJC_ASSOCIATION_RETAIN)
        loadCurrentNativeAd(adUnitID: loadPlan.currentAdUnitID, rootViewController: rootViewController)
    }
    
    private func loadCurrentNativeAd(adUnitID: String, rootViewController: UIViewController) {
        let priorityLabel = loadPlan?.isLoadingHighPriorityAd == true ? "high priority " : ""
        print("🔄 Loading \(priorityLabel)native ad")
        
        adLoader = AdLoader(
            adUnitID: adUnitID,
            rootViewController: rootViewController,
            adTypes: [.native],
            options: nil
        )
        adLoader?.delegate = self
        adLoader?.load(AdMobManager.shared.createAdRequest())
    }
    
    public func load(adUnitID: String? = nil, highAdUnitID: String? = nil) async throws -> NativeAd {
        try await withCheckedThrowingContinuation { continuation in
            load(adUnitID: adUnitID, highAdUnitID: highAdUnitID) { result in
                switch result {
                case .success(let ad):
                    continuation.resume(returning: ad)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    public func preload(adUnitID: String? = nil, highAdUnitID: String? = nil) {
        if !isLoaded && !isLoading {
            load(adUnitID: adUnitID, highAdUnitID: highAdUnitID)
        }
    }
}

// MARK: - AdLoaderDelegate
extension NativeAdManager: AdLoaderDelegate {
    nonisolated public func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        print("❌ Native ad failed to load: \(error.localizedDescription)")
        Task { @MainActor in
            if var loadPlan = self.loadPlan,
               let fallbackAdUnitID = loadPlan.advanceAfterFailure(),
               let rootViewController = self.loadRootViewController ?? AdMobManager.shared.getRootViewController() {
                self.loadPlan = loadPlan
                print("⚠️ Native high priority ad failed, loading fallback native ad")
                self.loadCurrentNativeAd(adUnitID: fallbackAdUnitID, rootViewController: rootViewController)
                return
            }
            
            self.isLoading = false
            self.isLoaded = false
            self.error = error
            
            // Trigger event callback
            self.events?.onAdFailedToLoad?(error)
            
            if let completion = objc_getAssociatedObject(self, "completion") as? ((Result<NativeAd, Error>) -> Void) {
                completion(.failure(error))
            }
        }
    }
}

// MARK: - NativeAdLoaderDelegate
extension NativeAdManager: NativeAdLoaderDelegate {
    nonisolated public func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        print("✅ Native ad loaded successfully")
        Task { @MainActor in
            self.isLoading = false
            self.isLoaded = true
            self.nativeAd = nativeAd
            nativeAd.delegate = self
            nativeAd.paidEventHandler = { adValue in
                AdMobPaidEventTracker.record(adValue: adValue, adFormat: "Native")
            }
            self.error = nil
            
            // Trigger event callback
            self.events?.onAdLoaded?(nativeAd)
            
            if let completion = objc_getAssociatedObject(self, "completion") as? ((Result<NativeAd, Error>) -> Void) {
                completion(.success(nativeAd))
            }
        }
    }
}

// MARK: - NativeAdManager NativeAdDelegate
extension NativeAdManager: NativeAdDelegate {
    nonisolated public func nativeAdDidRecordImpression(_ nativeAd: NativeAd) {
        print("📊 Native ad recorded impression")
        Task { @MainActor in
            self.events?.onAdImpression?()
        }
    }
    
    nonisolated public func nativeAdDidRecordClick(_ nativeAd: NativeAd) {
        print("👆 Native ad recorded click")
        Task { @MainActor in
            self.events?.onAdClicked?()
        }
    }
    
    nonisolated public func nativeAdWillPresentScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad will present screen")
        Task { @MainActor in
            self.events?.onAdWillPresentScreen?()
        }
    }
    
    nonisolated public func nativeAdWillDismissScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad will dismiss screen")
        Task { @MainActor in
            self.events?.onAdWillDismissScreen?()
        }
    }
    
    nonisolated public func nativeAdDidDismissScreen(_ nativeAd: NativeAd) {
        print("📱 Native ad did dismiss screen")
        Task { @MainActor in
            self.events?.onAdDidDismissScreen?()
        }
    }
}
