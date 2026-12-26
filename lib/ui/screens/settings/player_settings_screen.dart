import 'package:flutter/material.dart';

import '../../../services/app_settings.dart';
import '../../widgets/app_sheet.dart';
import '../../ordered_choice.dart';
import 'look_settings_screens.dart';
import 'settings_kit.dart';

/// Settings > Player: how the player looks.
class PlayerSettingsScreen extends StatefulWidget {
  const PlayerSettingsScreen({super.key});

  @override
  State<PlayerSettingsScreen> createState() => _PlayerSettingsScreenState();
}

class _PlayerSettingsScreenState extends State<PlayerSettingsScreen> {
  static const _backgrounds = [
    'I colori della copertina',
    'La copertina sfocata',
    'Nero',
    'I colori del tema',
  ];
  static const _bars = ['Normale', 'Sottile', 'Spessa', 'Ondulata', 'Con scintille'];
  static const _covers = ['Predefinita', 'Disco', 'Piccola', 'Con alone', 'A tutto schermo'];

  Future<void> _choose(Setting<int> setting, String title, List<String> labels) async {
    final value = await showChoiceSheet<int>(
      context,
      title: title,
      options: [for (var i = 0; i < labels.length; i++) (i, labels[i])],
      selected: setting.value,
    );
    if (value == null) return;
    await setting.set(value);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return SettingsPage(
      title: 'Player',
      children: [
        SettingsSection(
          title: 'Aspetto',
          children: [
            SettingLink(
              title: 'Copertina',
              subtitle: _covers[settings.playerCoverStyle.value.clamp(0, _covers.length - 1)],
              onTap: () => _choose(settings.playerCoverStyle, 'Copertina nel player', _covers),
            ),
            SettingLink(
              title: 'Sfondo',
              subtitle: _backgrounds[settings.playerBackground.value.clamp(0, 3)],
              onTap: () => _choose(settings.playerBackground, 'Sfondo del player', _backgrounds),
            ),
            SettingLink(
              title: 'Barra di avanzamento',
              subtitle: _bars[settings.seekBarStyle.value.clamp(0, _bars.length - 1)],
              onTap: () => _choose(settings.seekBarStyle, 'Barra di avanzamento', _bars),
            ),
            SettingSwitch(
              setting: settings.showCodec,
              title: 'Mostra il formato audio',
              subtitle: 'Codec, bitrate e frequenza sotto la barra',
            ),
          ],
        ),
        SettingsSection(
          title: 'Titolo',
          children: [
            SettingSwitch(
              setting: settings.playerTitleCentered,
              title: 'Titolo al centro',
              subtitle: 'Titolo e artista in mezzo invece che a sinistra',
            ),
            SettingSwitch(
              setting: settings.playerShowSource,
              title: 'Mostra la sorgente',
              subtitle: "Da dove suona il brano, sotto l'artista",
            ),
          ],
        ),
        SettingsSection(
          title: 'Pulsanti',
          footer: "Trascina una riga dalla maniglia per spostarla. Testo e coda restano "
              "raggiungibili scorrendo il player verso l'alto.",
          children: [
            SettingChoice(
              setting: settings.playerControlsStyle,
              title: 'Comandi',
              labels: const ['Predefiniti', 'In una capsula di vetro'],
              sheetTitle: 'Aspetto dei comandi di riproduzione',
            ),
            SettingSwitch(
              setting: settings.playerShowModes,
              title: 'Casuale e ripeti',
              subtitle: 'Accanto ai comandi di riproduzione',
            ),
            OrderedToggleList(
              choice: PlayerActions.buttons,
              order: settings.playerActionOrder,
              hidden: settings.playerHiddenActions,
              labels: PlayerActions.labels,
            ),
          ],
        ),
        SettingsSection(
          title: 'Comandi',
          children: [
            SettingSwitch(
              setting: settings.haptics,
              title: 'Vibrazione',
              subtitle: 'Quando cambi brano scorrendo sulla copertina',
            ),
          ],
        ),
      ],
    );
  }
}
