import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

final ValueNotifier<ThemeMode> appThemeModeNotifier =
    ValueNotifier<ThemeMode>(ThemeMode.system);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LugopApp());
}

class LugopApp extends StatelessWidget {
  const LugopApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeModeNotifier,
      builder: (context, currentThemeMode, _) {
        return MaterialApp(
          title: 'LUGOP RMS',
          debugShowCheckedModeBanner: false,
          themeMode: currentThemeMode,
          theme: ThemeData(
            primarySwatch: Colors.blue,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0066CC),
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            primarySwatch: Colors.blue,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0066CC),
              brightness: Brightness.dark,
            ),
          ),
          home: const WebViewScreen(),
        );
      },
    );
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({Key? key}) : super(key: key);

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController controller;

  // ============ LOCKED SCHOOL ID - SET AT BUILD TIME ============
  static const String schoolId = String.fromEnvironment('SCHOOL_ID', defaultValue: 'milonde cdss');
  static const String schoolName = String.fromEnvironment('SCHOOL_NAME', defaultValue: 'Milonde CDSS');
  // =============================================================

  // ============ DEVELOPER CONTACT LINKS ========================
  // TODO: Replace with your actual WhatsApp number (e.g., 265991234567) and Facebook page link
  static const String whatsappNumber = '265882192585';
  static const String facebookUrl = 'https://www.facebook.com/john.liwinya';
  // =============================================================

  // ============ SETTINGS KEYS & DEFAULTS =======================
  static const String _prefThemeModeKey = 'lugop_sec_theme_mode';
  static const String _prefFontSizeKey = 'lugop_sec_font_size';
  static const String _prefZoomEnabledKey = 'lugop_sec_zoom_enabled';
  static const String _appVersionLabel = '1.0.0';

  String _themeModePref = 'system'; // 'system', 'light', 'dark'
  String _fontSizePref = 'normal'; // 'small', 'normal', 'large', 'extra_large'
  bool _zoomEnabledPref = true;
  bool _prefsLoaded = false;
  // =============================================================

  String currentSubtitle = 'Mark Entry';
  bool isLoading = true;
  bool hasError = false;
  String errorMessage = '';

  String get markEntryUrl =>
      'https://lugopvisionaryrms.github.io/lugop-portal/?school=${Uri.encodeComponent(schoolId)}';

  String get reportPortalUrl =>
      'https://livingundergodofpossibilities.github.io/report-view/report.html?school=${Uri.encodeComponent(schoolId)}';

  @override
  void initState() {
    super.initState();

    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..enableZoom(_zoomEnabledPref)
      ..addJavaScriptChannel(
        'PdfDownloadChannel',
        onMessageReceived: (JavaScriptMessage message) async {
          final currentUrl = await controller.currentUrl() ?? '';
          if (currentUrl.contains('livingundergodofpossibilities.github.io') ||
              currentUrl.contains('lugopvisionaryrms.github.io') ||
              currentUrl.contains('script.google.com') ||
              currentUrl.contains('github.io')) {
            await _saveAndOpenPdfFromJson(message.message);
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final url = request.url.toLowerCase();

            // If web tries to logout, send back to dashboard
            if (url.contains('logout') || url == 'about:blank' || url == 'about:blank#blocked') {
              controller.loadRequest(Uri.parse(markEntryUrl));
              return NavigationDecision.prevent;
            }

            if (request.url.contains('livingundergodofpossibilities.github.io') ||
                request.url.contains('lugopvisionaryrms.github.io') ||
                request.url.contains('script.google.com') ||
                request.url.contains('googleusercontent.com') ||
                request.url.contains('google.com') ||
                request.url.contains('github.io')) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onPageStarted: (String url) {
            if (mounted) {
              setState(() {
                isLoading = true;
                hasError = false;
              });
            }
          },
          onPageFinished: (String url) async {
            if (mounted) {
              setState(() {
                isLoading = false;
              });
            }

            // Apply saved display settings to loaded page without reloading
            await _applyWebViewDisplaySettings();

            // Fix white screen after logout
            if (url.toLowerCase() == 'about:blank' || url.toLowerCase().contains('logout')) {
              await Future.delayed(const Duration(milliseconds: 300));
              if (mounted) {
                controller.loadRequest(Uri.parse(markEntryUrl));
              }
              return;
            }

            // Check if page content is empty white screen
            try {
              final result = await controller.runJavaScriptReturningResult(
                  "document.body.innerHTML.length");
              final len = int.tryParse(result.toString()) ?? 1000;
              if (len < 100) {
                if (mounted) {
                  controller.loadRequest(Uri.parse(markEntryUrl));
                }
              }
            } catch (_) {}
          },
          onWebResourceError: (WebResourceError error) {
            if (mounted) {
              setState(() {
                isLoading = false;
                hasError = true;
                errorMessage = error.description;
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(markEntryUrl));

    _loadSavedSettings();
  }

  Future<void> _loadSavedSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(_prefThemeModeKey) ?? 'system';
      final savedFont = prefs.getString(_prefFontSizeKey) ?? 'normal';
      final savedZoom = prefs.getBool(_prefZoomEnabledKey) ?? true;

      if (!mounted) return;
      setState(() {
        _themeModePref = savedTheme;
        _fontSizePref = savedFont;
        _zoomEnabledPref = savedZoom;
        _prefsLoaded = true;
      });

      _syncFlutterThemeMode(savedTheme);
      await _applyWebViewDisplaySettings();
    } catch (_) {
      if (mounted) {
        setState(() {
          _prefsLoaded = true;
        });
      }
    }
  }

  void _syncFlutterThemeMode(String mode) {
    if (mode == 'light') {
      appThemeModeNotifier.value = ThemeMode.light;
    } else if (mode == 'dark') {
      appThemeModeNotifier.value = ThemeMode.dark;
    } else {
      appThemeModeNotifier.value = ThemeMode.system;
    }
  }

  int _fontZoomPercent(String sizeKey) {
    switch (sizeKey) {
      case 'small':
        return 85;
      case 'large':
        return 115;
      case 'extra_large':
        return 130;
      case 'normal':
      default:
        return 100;
    }
  }

  String _fontSizeLabel(String sizeKey) {
    switch (sizeKey) {
      case 'small':
        return 'Small';
      case 'large':
        return 'Large';
      case 'extra_large':
        return 'Extra Large';
      case 'normal':
      default:
        return 'Normal';
    }
  }

  String _themeModeLabel(String modeKey) {
    switch (modeKey) {
      case 'light':
        return 'Light Mode';
      case 'dark':
        return 'Dark Mode';
      case 'system':
      default:
        return 'System Default';
    }
  }

  Future<void> _applyWebViewDisplaySettings() async {
    try {
      await controller.enableZoom(_zoomEnabledPref);

      final int zoomPercent = _fontZoomPercent(_fontSizePref);
      final double scaleFactor = zoomPercent / 100.0;
      final bool applyDarkOverlay = _themeModePref == 'dark';

      final String jsCode = '''
        (function() {
          try {
            var root = document.documentElement;
            var body = document.body;
            if (root) {
              root.style.fontSize = '${zoomPercent}%';
              if ('zoom' in root.style) {
                root.style.zoom = '${scaleFactor}';
              }
            }
            if (body) {
              body.style.fontSize = '${(scaleFactor).toStringAsFixed(2)}rem';
            }

            var styleId = 'lugop_dark_mode_helper';
            var existingStyle = document.getElementById(styleId);
            if (${applyDarkOverlay ? 'true' : 'false'}) {
              if (!existingStyle) {
                var s = document.createElement('style');
                s.id = styleId;
                s.innerHTML = 'html { filter: invert(0.92) hue-rotate(180deg); background: #121212 !important; } img, video, canvas, svg { filter: invert(1) hue-rotate(180deg); }';
                (document.head || document.documentElement).appendChild(s);
              }
            } else if (existingStyle) {
              existingStyle.remove();
            }

            var metaViewport = document.querySelector('meta[name="viewport"]');
            if (metaViewport) {
              var content = metaViewport.getAttribute('content') || '';
              content = content.replace(/user-scalable=(no|yes)/gi, '');
              content = content.replace(/maximum-scale=[0-9.]+/gi, '');
              if (${_zoomEnabledPref ? 'true' : 'false'}) {
                content = content + ', user-scalable=yes, maximum-scale=4.0';
              } else {
                content = content + ', user-scalable=no, maximum-scale=1.0';
              }
              metaViewport.setAttribute('content', content.replace(/^,\\s*/, ''));
            }
          } catch (e) {}
        })();
      ''';

      await controller.runJavaScript(jsCode);
    } catch (_) {}
  }

  Future<void> _updateThemeMode(String newMode) async {
    setState(() => _themeModePref = newMode);
    _syncFlutterThemeMode(newMode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeModeKey, newMode);
    await _applyWebViewDisplaySettings();
  }

  Future<void> _updateFontSize(String newFontSize) async {
    setState(() => _fontSizePref = newFontSize);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefFontSizeKey, newFontSize);
    await _applyWebViewDisplaySettings();
  }

  Future<void> _updateZoomEnabled(bool enabled) async {
    setState(() => _zoomEnabledPref = enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefZoomEnabledKey, enabled);
    await _applyWebViewDisplaySettings();
  }

  Future<void> _confirmAndResetSettings(BuildContext sheetContext) async {
    final bool? confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: const [
              Icon(Icons.restore, color: Color(0xFF0066CC)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reset Settings?',
                  style: TextStyle(
                    color: Color(0xFF0066CC),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'This will restore Theme Mode to System Default, Font Size to Normal, and Zoom to Enabled.\n\nStudent marks, school records, and portal data will not be affected.',
            style: TextStyle(fontSize: 14, height: 1.35),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0066CC),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('RESET'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      setState(() {
        _themeModePref = 'system';
        _fontSizePref = 'normal';
        _zoomEnabledPref = true;
      });
      _syncFlutterThemeMode('system');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefThemeModeKey, 'system');
      await prefs.setString(_prefFontSizeKey, 'normal');
      await prefs.setBool(_prefZoomEnabledKey, true);
      await _applyWebViewDisplaySettings();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settings restored to default values.'),
            backgroundColor: Color(0xFF0066CC),
          ),
        );
      }
    }
  }

  void _openSettingsModal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            final bool isDarkSurface = Theme.of(context).brightness == Brightness.dark;
            final Color cardBg = isDarkSurface ? const Color(0xFF1E242B) : const Color(0xFFF5F8FC);

            return SafeArea(
              child: DraggableScrollableSheet(
                initialChildSize: 0.82,
                minChildSize: 0.5,
                maxChildSize: 0.94,
                expand: false,
                builder: (context, scrollController) {
                  return Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        decoration: const BoxDecoration(
                          color: Color(0xFF0066CC),
                          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.settings, color: Colors.white),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Settings',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white),
                              onPressed: () => Navigator.of(sheetContext).pop(),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (!_prefsLoaded)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: LinearProgressIndicator(color: Color(0xFF0066CC)),
                              ),

                            // A. Theme Mode
                            _buildSectionHeading('A. Theme Mode'),
                            Container(
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  RadioListTile<String>(
                                    title: const Text('System Default'),
                                    subtitle: const Text('Follows device theme'),
                                    activeColor: const Color(0xFF0066CC),
                                    value: 'system',
                                    groupValue: _themeModePref,
                                    onChanged: (val) async {
                                      if (val == null) return;
                                      setModalState(() {});
                                      await _updateThemeMode(val);
                                    },
                                  ),
                                  RadioListTile<String>(
                                    title: const Text('Light Mode'),
                                    subtitle: const Text('Clean bright interface'),
                                    activeColor: const Color(0xFF0066CC),
                                    value: 'light',
                                    groupValue: _themeModePref,
                                    onChanged: (val) async {
                                      if (val == null) return;
                                      setModalState(() {});
                                      await _updateThemeMode(val);
                                    },
                                  ),
                                  RadioListTile<String>(
                                    title: const Text('Dark Mode'),
                                    subtitle: const Text('Easier on eyes in low light'),
                                    activeColor: const Color(0xFF0066CC),
                                    value: 'dark',
                                    groupValue: _themeModePref,
                                    onChanged: (val) async {
                                      if (val == null) return;
                                      setModalState(() {});
                                      await _updateThemeMode(val);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // B. Font Size
                            _buildSectionHeading('B. Portal Font Size'),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: DropdownButtonFormField<String>(
                                value: _fontSizePref,
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  prefixIcon: Icon(Icons.format_size, color: Color(0xFF0066CC)),
                                  labelText: 'Select Text Size',
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'small', child: Text('Small (85%)')),
                                  DropdownMenuItem(value: 'normal', child: Text('Normal (100%)')),
                                  DropdownMenuItem(value: 'large', child: Text('Large (115%)')),
                                  DropdownMenuItem(value: 'extra_large', child: Text('Extra Large (130%)')),
                                ],
                                onChanged: (val) async {
                                  if (val == null) return;
                                  setModalState(() {});
                                  await _updateFontSize(val);
                                },
                              ),
                            ),
                            const SizedBox(height: 18),

                            // C. Zoom Settings
                            _buildSectionHeading('C. Page Zoom'),
                            Container(
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: SwitchListTile(
                                secondary: const Icon(Icons.zoom_in, color: Color(0xFF0066CC)),
                                title: const Text('Enable Page Zoom'),
                                subtitle: Text(
                                  _zoomEnabledPref
                                      ? 'Pinch and zoom enabled in portal'
                                      : 'Zoom disabled for fixed view',
                                ),
                                activeColor: const Color(0xFF0066CC),
                                value: _zoomEnabledPref,
                                onChanged: (val) async {
                                  setModalState(() {});
                                  await _updateZoomEnabled(val);
                                },
                              ),
                            ),
                            const SizedBox(height: 18),

                            // D. Reset Settings
                            _buildSectionHeading('D. Reset Preferences'),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Active: ${_themeModeLabel(_themeModePref)} • ${_fontSizeLabel(_fontSizePref)} • Zoom ${_zoomEnabledPref ? "On" : "Off"}',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF0066CC),
                                        side: const BorderSide(color: Color(0xFF0066CC)),
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                      ),
                                      icon: const Icon(Icons.restart_alt),
                                      label: const Text(
                                        'Reset Settings to Default',
                                        style: TextStyle(fontWeight: FontWeight.bold),
                                      ),
                                      onPressed: () async {
                                        await _confirmAndResetSettings(sheetContext);
                                        setModalState(() {});
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // E. About LUGOP RMS
                            _buildSectionHeading('E. About LUGOP RMS'),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF0066CC).withOpacity(0.25),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'LUGOP Secondary RMS',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0066CC),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'School: $schoolName ($schoolId)',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Developer: LUGOP Visionary',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Version: $_appVersionLabel',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Mobile portal companion for LUGOP Secondary School Report Management System, supporting mark entry, report viewing, and PDF report downloads.',
                                    style: TextStyle(fontSize: 13, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSectionHeading(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Color(0xFF0066CC),
        ),
      ),
    );
  }

  // Show themed confirmation dialog before exiting LUGOP RMS
  Future<void> _showExitConfirmationDialog() async {
    if (!mounted) return;

    final shouldExit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          title: Row(
            children: const [
              Icon(Icons.exit_to_app, color: Color(0xFF0066CC), size: 24),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Exit LUGOP RMS?',
                  style: TextStyle(
                    color: Color(0xFF0066CC),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'Are you sure you want to exit the application?',
            style: TextStyle(
              fontSize: 15,
              color: Colors.black87,
              height: 1.35,
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF0066CC),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                'CANCEL',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0066CC),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                'EXIT',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (shouldExit == true && mounted) {
      await SystemNavigator.pop();
    }
  }

  // Helper method to launch external apps (WhatsApp & Facebook)
  Future<void> _launchExternalUrl(String urlString) async {
    final Uri uri = Uri.parse(urlString);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open link')),
        );
      }
    }
  }

  // Show dialog box for Suggestions & Feedback
  void _showFeedbackDialog() {
    final TextEditingController feedbackController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Suggestions & Feedback'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Have a suggestion or facing an issue? Send it directly to the developer!',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: feedbackController,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Type your feedback here...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0066CC)),
            onPressed: () async {
              final feedback = feedbackController.text.trim();
              if (feedback.isNotEmpty) {
                final Uri emailUri = Uri(
                  scheme: 'mailto',
                  path: 'lugopvisionaryrms@gmail.com',
                  query: 'subject=LUGOP RMS Feedback from $schoolName&body=${Uri.encodeComponent(feedback)}',
                );
                if (await canLaunchUrl(emailUri)) {
                  await launchUrl(emailUri);
                }
              }
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Thank you! Opening email to send feedback.'),
                  backgroundColor: Colors.green,
                ),
              );
            },
            child: const Text('Submit', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAndOpenPdfFromJson(String jsonPayload) async {
    try {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Downloading LUGOP Report Card...'),
          backgroundColor: Color(0xFF0066CC),
          duration: Duration(seconds: 2),
        ),
      );

      final data = jsonDecode(jsonPayload);
      final String base64String = data['base64'];
      final String rawFileName = data['fileName'] ?? 'Report.pdf';

      String fileName = rawFileName.split('/').last.split('\\').last;
      fileName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_');
      if (!fileName.toLowerCase().endsWith('.pdf')) {
        fileName = '$fileName.pdf';
      }
      if (fileName.length > 60) {
        fileName = fileName.substring(fileName.length - 60);
      }
      if (fileName.trim().isEmpty || fileName == '.pdf') {
        fileName = 'LUGOP_Report_${DateTime.now().millisecondsSinceEpoch}.pdf';
      }

      String cleanBase64 = base64String.contains(',')
          ? base64String.split(',').last
          : base64String;
      cleanBase64 = cleanBase64.replaceAll('\n', '').replaceAll('\r', '').trim();

      if (cleanBase64.length > 15 * 1024 * 1024) {
        throw Exception('File too large');
      }

      final bytes = base64Decode(cleanBase64);
      if (bytes.length > 10 * 1024 * 1024) {
        throw Exception('PDF too large');
      }

      final dir = await getApplicationDocumentsDirectory();
      final filePath = '${dir.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      final result = await OpenFile.open(file.path);
      if (result.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open PDF: ${result.message}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to open PDF: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await controller.canGoBack()) {
          await controller.goBack();
        } else {
          await _showExitConfirmationDialog();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0066CC),
          elevation: 0,
          title: Row(
            children: [
              Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(4),
                child: Image.asset(
                  'assets/logo.png',
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.school, color: Color(0xFF0066CC)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LUGOP RMS - $schoolName',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      currentSubtitle,
                      style: const TextStyle(
                        color: Colors.yellowAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.menu, color: Colors.white),
              onSelected: (String value) {
                if (value == 'mark_entry') {
                  setState(() {
                    isLoading = true;
                    currentSubtitle = 'Mark Entry';
                  });
                  controller.loadRequest(Uri.parse(markEntryUrl));
                } else if (value == 'report_portal') {
                  setState(() {
                    isLoading = true;
                    currentSubtitle = 'Report Portal';
                  });
                  controller.loadRequest(Uri.parse(reportPortalUrl));
                } else if (value == 'settings') {
                  _openSettingsModal();
                } else if (value == 'whatsapp') {
                  _launchExternalUrl('https://wa.me/$whatsappNumber?text=Hello%20LUGOP%20RMS%20Support');
                } else if (value == 'facebook') {
                  _launchExternalUrl(facebookUrl);
                } else if (value == 'feedback') {
                  _showFeedbackDialog();
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'mark_entry',
                  child: Row(
                    children: [
                      Icon(Icons.edit_note, color: Colors.blue),
                      SizedBox(width: 8),
                      Text('Mark Entry'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'report_portal',
                  child: Row(
                    children: [
                      Icon(Icons.assessment, color: Colors.green),
                      SizedBox(width: 8),
                      Text('Report Portal'),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'settings',
                  child: Row(
                    children: [
                      Icon(Icons.settings, color: Color(0xFF0066CC)),
                      SizedBox(width: 8),
                      Text('Settings'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'whatsapp',
                  child: Row(
                    children: [
                      Icon(Icons.chat, color: Colors.teal),
                      SizedBox(width: 8),
                      Text('WhatsApp Support'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'facebook',
                  child: Row(
                    children: [
                      Icon(Icons.facebook, color: Colors.blue),
                      SizedBox(width: 8),
                      Text('Facebook Page'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'feedback',
                  child: Row(
                    children: [
                      Icon(Icons.feedback, color: Colors.orange),
                      SizedBox(width: 8),
                      Text('Suggestions & Feedback'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: controller),
            if (isLoading)
              Container(
                color: Colors.white,
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Color(0xFF0066CC),
                        ),
                      ),
                      SizedBox(height: 20),
                      Text(
                        'Loading LUGOP RMS Portal...',
                        style: TextStyle(
                          color: Color(0xFF0066CC),
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (hasError)
              Container(
                color: Colors.white,
                width: double.infinity,
                height: double.infinity,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0066CC).withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.wifi_off,
                        size: 60,
                        color: Color(0xFF0066CC),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'No Internet Connection',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load $currentSubtitle\nfor $schoolName',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Please check:\n• Mobile data / WiFi is ON\n• Airplane mode is OFF',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'School: $schoolId',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.grey,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 30),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0066CC),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        setState(() {
                          hasError = false;
                          isLoading = true;
                        });
                        controller.reload();
                      },
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text(
                        'RETRY',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}