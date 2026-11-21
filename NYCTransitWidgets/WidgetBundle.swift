import SwiftUI
import WidgetKit

@main
struct NYCTransitWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TransitWidget()
        TrainLiveActivity()
    }
}
