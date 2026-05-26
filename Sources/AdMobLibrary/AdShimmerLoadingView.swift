//
//  AdShimmerLoadingView.swift
//  AdMobLibrary
//
//  Loading placeholder for ads.
//

import SwiftUI

/// Shimmer placeholder shown while an ad is loading.
public struct AdShimmerLoadingView: View {
    private let height: CGFloat
    private let cornerRadius: CGFloat
    
    public init(height: CGFloat = 120, cornerRadius: CGFloat = 12) {
        self.height = height
        self.cornerRadius = cornerRadius
    }
    
    public var body: some View {
        NativeAdShimmerPlaceholder(height: height, cornerRadius: cornerRadius)
    }
}

private struct NativeAdShimmerPlaceholder: View {
    let height: CGFloat
    let cornerRadius: CGFloat
    
    private let backgroundColor = Color(red: 0.96, green: 0.96, blue: 0.96)
    private let blockColor = Color(red: 0.86, green: 0.86, blue: 0.86)
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            shimmerBlock(width: 24, height: 16, cornerRadius: 4)
            
            HStack(alignment: .top, spacing: 12) {
                shimmerBlock(width: 48, height: 48, cornerRadius: 8)
                
                VStack(alignment: .leading, spacing: 8) {
                    shimmerBlock(widthRatio: 0.72, height: 14, cornerRadius: 4)
                    shimmerBlock(widthRatio: 0.48, height: 10, cornerRadius: 4)
                }
            }
            
            shimmerBlock(widthRatio: 0.92, height: 12, cornerRadius: 4)
            shimmerBlock(widthRatio: 0.68, height: 12, cornerRadius: 4)
            
            Spacer(minLength: 0)
            
            shimmerBlock(widthRatio: 1, height: 36, cornerRadius: 8)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shimmering()
        .accessibilityLabel("Ad loading")
    }
    
    private func shimmerBlock(
        width: CGFloat? = nil,
        widthRatio: CGFloat? = nil,
        height: CGFloat,
        cornerRadius: CGFloat
    ) -> some View {
        GeometryReader { geometry in
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(blockColor)
                .frame(
                    width: width ?? geometry.size.width * min(max(widthRatio ?? 1, 0), 1),
                    height: height
                )
        }
        .frame(height: height)
    }
}

private extension View {
    func shimmering() -> some View {
        modifier(ShimmerEffect())
    }
}

private struct ShimmerEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1.2
    
    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geometry in
                    shimmerGradient
                        .frame(width: max(geometry.size.width * 0.45, 80))
                        .rotationEffect(.degrees(18))
                        .offset(x: phase * geometry.size.width)
                }
                .blendMode(.plusLighter)
                .mask(content)
                .allowsHitTesting(false)
            }
            .onAppear {
                guard !reduceMotion else { return }
                phase = -1.2
                withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                    phase = 1.8
                }
            }
    }
    
    private var shimmerGradient: LinearGradient {
        LinearGradient(
            colors: [
                .clear,
                Color.white.opacity(0.55),
                .clear
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}
