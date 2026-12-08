import 'package:cupertino_ui/cupertino_ui.dart';

import 'municipal_forecast_screen.dart';

/// Legacy entry point for general forecast; forwards directly to the unified
/// Apple Liquid Glass Prediction Screen on the Catalonia General tab.
class GeneralForecastScreen extends StatelessWidget {
  const GeneralForecastScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const MunicipalForecastScreen(initialTabIndex: 1);
  }
}
