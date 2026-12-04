import SwiftUI
import WidgetKit

@main
struct TracksideWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TransitWidget()
        NearestTwoWidget()
        TrainLiveActivity()
    }
}
