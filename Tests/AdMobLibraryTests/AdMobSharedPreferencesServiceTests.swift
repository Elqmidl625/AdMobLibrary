import Foundation
import XCTest
@testable import AdMobLibrary

final class AdMobSharedPreferencesServiceTests: XCTestCase {
    
    private var suiteName: String!
    private var userDefaults: UserDefaults!
    private var service: AdMobSharedPreferencesService!
    
    override func setUp() {
        super.setUp()
        
        suiteName = "AdMobSharedPreferencesServiceTests.\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: suiteName)
        userDefaults.removePersistentDomain(forName: suiteName)
        service = AdMobSharedPreferencesService(userDefaults: userDefaults)
    }
    
    override func tearDown() {
        userDefaults.removePersistentDomain(forName: suiteName)
        service = nil
        userDefaults = nil
        suiteName = nil
        
        super.tearDown()
    }
    
    func testDefaultIsFalseWhenFullAdsKeyIsMissing() {
        XCTAssertFalse(service.isFullAds)
        XCTAssertFalse(service.getFullAdsValue())
    }
    
    func testPositivePaidRevenueSetsFullAdsTrue() {
        let didSetFullAds = service.recordPaidRevenue(valueMicros: NSDecimalNumber(value: 1))
        
        XCTAssertTrue(didSetFullAds)
        XCTAssertTrue(service.isFullAds)
        XCTAssertTrue(userDefaults.bool(forKey: AdMobSharedPreferencesService.fullAdsKey))
    }
    
    func testZeroPaidRevenueDoesNotSetFullAdsTrue() {
        let didSetFullAds = service.recordPaidRevenue(valueMicros: NSDecimalNumber(value: 0))
        
        XCTAssertFalse(didSetFullAds)
        XCTAssertFalse(service.isFullAds)
        XCTAssertFalse(userDefaults.bool(forKey: AdMobSharedPreferencesService.fullAdsKey))
    }
    
    func testPositivePaidRevenueReturnsFalseWhenFullAdsIsAlreadyTrue() {
        XCTAssertTrue(service.recordPaidRevenue(valueMicros: NSDecimalNumber(value: 1)))
        XCTAssertFalse(service.recordPaidRevenue(valueMicros: NSDecimalNumber(value: 2)))
        XCTAssertTrue(service.isFullAds)
    }
    
    func testFullAdsTrueIsReadBackFromStorage() {
        service.recordPaidRevenue(valueMicros: NSDecimalNumber(value: 10))
        
        let reloadedService = AdMobSharedPreferencesService(userDefaults: userDefaults)
        
        XCTAssertTrue(reloadedService.isFullAds)
    }
}

final class NativeAdUnitIDLoadPlanTests: XCTestCase {
    
    func testUsesFallbackOnlyWhenHighAdUnitIDIsMissing() {
        var loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: "nativeFullSplash",
            highAdUnitID: nil,
            defaultAdUnitID: "defaultNative"
        )
        
        XCTAssertEqual(loadPlan.currentAdUnitID, "nativeFullSplash")
        XCTAssertFalse(loadPlan.isLoadingHighPriorityAd)
        XCTAssertNil(loadPlan.advanceAfterFailure())
    }
    
    func testUsesFallbackOnlyWhenHighAdUnitIDIsEmpty() {
        var loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: "nativeFullSplash",
            highAdUnitID: "   ",
            defaultAdUnitID: "defaultNative"
        )
        
        XCTAssertEqual(loadPlan.currentAdUnitID, "nativeFullSplash")
        XCTAssertNil(loadPlan.advanceAfterFailure())
    }
    
    func testLoadsHighPriorityBeforeFallback() {
        var loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: "nativeFullSplash",
            highAdUnitID: "nativeFullSplashHigh",
            defaultAdUnitID: "defaultNative"
        )
        
        XCTAssertEqual(loadPlan.currentAdUnitID, "nativeFullSplashHigh")
        XCTAssertTrue(loadPlan.isLoadingHighPriorityAd)
        XCTAssertEqual(loadPlan.advanceAfterFailure(), "nativeFullSplash")
        XCTAssertFalse(loadPlan.isLoadingHighPriorityAd)
        XCTAssertNil(loadPlan.advanceAfterFailure())
    }
    
    func testDoesNotDuplicateSameHighAndFallbackID() {
        var loadPlan = NativeAdUnitIDLoadPlan(
            adUnitID: "nativeFullSplash",
            highAdUnitID: "nativeFullSplash",
            defaultAdUnitID: "defaultNative"
        )
        
        XCTAssertEqual(loadPlan.currentAdUnitID, "nativeFullSplash")
        XCTAssertFalse(loadPlan.isLoadingHighPriorityAd)
        XCTAssertNil(loadPlan.advanceAfterFailure())
    }
}
