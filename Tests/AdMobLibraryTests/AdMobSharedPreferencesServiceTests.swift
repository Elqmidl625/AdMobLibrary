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
