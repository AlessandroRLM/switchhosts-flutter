import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/app_configs.dart';
import '../theme/switch_hosts_theme.dart';
import 'preferences_widgets.dart';

final class PreferencesProxyTab extends StatelessWidget {
  const PreferencesProxyTab({
    required this.i18n,
    required this.useProxy,
    required this.protocol,
    required this.hostController,
    required this.portController,
    required this.isSaving,
    required this.statusMessage,
    required this.statusIsError,
    required this.onUseProxyChanged,
    required this.onProtocolChanged,
    required this.onSaveProxy,
    super.key,
  });

  final SwitchHostsI18n i18n;
  final bool useProxy;
  final ProxyProtocol protocol;
  final TextEditingController hostController;
  final TextEditingController portController;
  final bool isSaving;
  final String? statusMessage;
  final bool statusIsError;
  final ValueChanged<bool> onUseProxyChanged;
  final ValueChanged<ProxyProtocol> onProtocolChanged;
  final VoidCallback onSaveProxy;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PrefCheckboxRow(
            checkboxKey: const Key('pref_use_proxy'),
            value: useProxy,
            label: i18n.trans('use_proxy'),
            onChanged: onUseProxyChanged,
          ),
          const SizedBox(height: 16),
          PrefSectionLabel(text: i18n.trans('protocol')),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: PrefDropdownBox<ProxyProtocol>(
              dropdownKey: const Key('pref_proxy_protocol'),
              value: protocol,
              items: <DropdownMenuItem<ProxyProtocol>>[
                for (final proto in ProxyProtocol.values)
                  DropdownMenuItem<ProxyProtocol>(
                    value: proto,
                    child: Text(proto.wireName.toUpperCase()),
                  ),
              ],
              onChanged: (ProxyProtocol? next) {
                if (next != null) {
                  onProtocolChanged(next);
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PrefSectionLabel(text: i18n.trans('host')),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('pref_proxy_host'),
                      controller: hostController,
                      style: TextStyle(fontSize: 13, color: colors.fontColor),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '127.0.0.1',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: colors.fontWeak,
                        ),
                        filled: true,
                        fillColor: colors.mainBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.border0),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PrefSectionLabel(text: i18n.trans('port')),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('pref_proxy_port'),
                      controller: portController,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      style: TextStyle(fontSize: 13, color: colors.fontColor),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '8080',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: colors.fontWeak,
                        ),
                        filled: true,
                        fillColor: colors.mainBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.border0),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('pref_proxy_save_button'),
              onPressed: isSaving ? null : onSaveProxy,
              child: Text(i18n.trans('btn_ok')),
            ),
          ),
          if (statusMessage case final message?) ...<Widget>[
            const SizedBox(height: 12),
            PrefStatusBanner(
              bannerKey: const Key('pref_proxy_status'),
              message: message,
              isError: statusIsError,
            ),
          ],
        ],
      ),
    );
  }
}
