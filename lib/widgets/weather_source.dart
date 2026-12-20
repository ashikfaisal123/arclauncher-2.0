import 'package:flutter/material.dart';

import '../flauncher_channel.dart';

const _weatherProvider = 'https://open-meteo.com/';
const _weatherLicense = 'https://creativecommons.org/licenses/by/4.0/';

Future<bool> _openWeatherLink(String url) =>
    FLauncherChannel().launchWatchNextItem(null, null, url);

Future<void> showWeatherDataCredits(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Weather data source'),
    content: const Text(
      'Weather data by Open-Meteo · CC BY 4.0. '
      'Arc rounds temperatures and turns condition codes into animated icons.',
    ),
    actions: [
      TextButton(
        onPressed: () => _openWeatherLink(_weatherProvider),
        child: const Text('Open-Meteo'),
      ),
      TextButton(
        onPressed: () => _openWeatherLink(_weatherLicense),
        child: const Text('CC BY 4.0'),
      ),
      TextButton(
        autofocus: true,
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Done'),
      ),
    ],
  ),
);

class WeatherSourceHeading extends StatelessWidget {
  const WeatherSourceHeading({
    required this.child,
    this.onDoubleTap,
    super.key,
  });

  final Widget child;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    hint: 'Weather source',
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onDoubleTap: onDoubleTap,
        onTap: () async {
          final opened = await _openWeatherLink(_weatherProvider);
          if (!opened && context.mounted) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(
                content: Text('Could not open the weather source.'),
              ),
            );
          }
        },
        child: child,
      ),
    ),
  );
}
