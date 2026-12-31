//
//  WalletWidgetBundle.swift
//  WalletWidget
//
//  Created by macOS on 03.06.2026.
//

import WidgetKit
import SwiftUI

@main
struct WalletWidgetBundle: WidgetBundle {
    var body: some Widget {
        WalletWidget()
        ChartWidget()
        DonutWidget()
        BarsWidget()
        BudgetWidget()
    }
}
