//
//  AdMobSharedPreferencesService.swift
//  AdMobLibrary
//
//  Persistent flags backed by UserDefaults.
//

import Foundation
import GoogleMobileAds

/// User classification storage equivalent to SharedPreferences on Flutter.
public final class AdMobSharedPreferencesService {
    
    public static let shared = AdMobSharedPreferencesService()
    public static let fullAdsKey = "FULL_ADS"
    
    private let userDefaults: UserDefaults
    
    public var isFullAds: Bool {
        getFullAdsValue()
    }
    
    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }
    
    /// Returns false when FULL_ADS has never been persisted.
    public func getFullAdsValue() -> Bool {
        userDefaults.bool(forKey: Self.fullAdsKey)
    }
    
    /// Marks the user as Full ads. This is intentionally one-way.
    public func setFullAdsValue() {
        guard !getFullAdsValue() else { return }
        userDefaults.set(true, forKey: Self.fullAdsKey)
    }
    
    /// Persists FULL_ADS when a paid event reports positive revenue micros.
    /// - Returns: true only when this call changes FULL_ADS from false to true.
    @discardableResult
    public func recordPaidRevenue(valueMicros: NSDecimalNumber) -> Bool {
        guard valueMicros.compare(NSDecimalNumber(value: 0)) == .orderedDescending else {
            return false
        }
        
        guard !getFullAdsValue() else {
            return false
        }
        
        userDefaults.set(true, forKey: Self.fullAdsKey)
        return true
    }
}

enum AdMobPaidEventTracker {
    
    static func record(adValue: AdValue, adFormat: String) {
        let didSetFullAds = AdMobSharedPreferencesService.shared.recordPaidRevenue(
            valueMicros: adValue.value
        )
        
        print("💰 \(adFormat) paid event: \(adValue.value) micros \(adValue.currencyCode)")
        
        if didSetFullAds {
            print("✅ FULL_ADS set to true")
        }
    }
}
