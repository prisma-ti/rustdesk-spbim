import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/address_book.dart';
import 'package:flutter_hbb/common/widgets/autocomplete.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import 'brand_config.dart';
import 'spbim_theme.dart';

enum SpbimNavSection {
  overview,
  departments,
  favorites,
  recent,
  transfers,
}

enum _ConnectMode { control, files, terminal }

class SpbimHubShell extends StatefulWidget {
  final Widget systemNotices;

  const SpbimHubShell({
    Key? key,
    required this.systemNotices,
  }) : super(key: key);

  @override
  State<SpbimHubShell> createState() => _SpbimHubShellState();
}

class _SpbimHubShellState extends State<SpbimHubShell> {
  final Rx<SpbimNavSection> _section = SpbimNavSection.overview.obs;
  final IDTextEditingController _idController = IDTextEditingController();
  final TextEditingController _transferIdController = TextEditingController();
  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  _ConnectMode _connectMode = _ConnectMode.control;
  bool _hidePassword = false;
  String _selectedDepartment = 'Todos';
  String _serverHostLabel = BrandConfig.defaultServerHost;
  Timer? _statusTimer;
  Iterable<Peer> _autocompleteOpts = const Iterable<Peer>.empty();

  @override
  void initState() {
    super.initState();
    _allPeersLoader.init(setState);
    _allPeersLoader.getAllPeers();
    _loadInitialInfo();
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refreshConnectStatus();
    });
    _refreshConnectStatus();

    if (!Get.isRegistered<IDTextEditingController>()) {
      Get.put<IDTextEditingController>(_idController);
    }
  }

  Future<void> _loadInitialInfo() async {
    final lastId = await bind.mainGetLastRemoteId();
    if (mounted && lastId.isNotEmpty && _idController.text.isEmpty) {
      setState(() {
        _idController.id = lastId;
      });
    }
    final customHost =
        bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
    if (mounted && customHost.isNotEmpty) {
      setState(() {
        _serverHostLabel = customHost;
      });
    }
  }

  Future<void> _refreshConnectStatus() async {
    try {
      final raw = await bind.mainGetConnectStatus();
      final status = jsonDecode(raw) as Map<String, dynamic>;
      final statusNum = status['status_num'] as int? ?? -1;
      if (statusNum == 0) {
        stateGlobal.svcStatus.value = SvcStatus.connecting;
      } else if (statusNum == 1) {
        stateGlobal.svcStatus.value = SvcStatus.ready;
      } else {
        stateGlobal.svcStatus.value = SvcStatus.notReady;
      }
    } catch (_) {
      // Ignora erro transitorio durante inicializacao do servico.
    }
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _allPeersLoader.clear();
    _transferIdController.dispose();
    if (Get.isRegistered<IDTextEditingController>()) {
      Get.delete<IDTextEditingController>();
    }
    _idController.dispose();
    super.dispose();
  }

  void _triggerConnect(String rawId, {_ConnectMode? overrideMode}) {
    final cleanId = trimID(rawId.trim());
    if (cleanId.isEmpty) {
      showToast('Informe o ID ou estacao de destino');
      return;
    }
    final mode = overrideMode ?? _connectMode;
    connect(
      context,
      cleanId,
      isFileTransfer: mode == _ConnectMode.files,
      isTerminal: mode == _ConnectMode.terminal,
    );
  }

  List<Peer> _mergedPeers() {
    final byId = <String, Peer>{};
    void addAll(Iterable<Peer> list) {
      for (final peer in list) {
        if (peer.id.isEmpty) continue;
        final existing = byId[peer.id];
        if (existing == null) {
          byId[peer.id] = Peer.copy(peer);
        } else {
          if (peer.online) existing.online = true;
          if (existing.device_group_name.isEmpty &&
              peer.device_group_name.isNotEmpty) {
            existing.device_group_name = peer.device_group_name;
          }
          if (existing.alias.isEmpty && peer.alias.isNotEmpty) {
            existing.alias = peer.alias;
          }
          if (existing.hostname.isEmpty && peer.hostname.isNotEmpty) {
            existing.hostname = peer.hostname;
          }
          if (existing.platform.isEmpty && peer.platform.isNotEmpty) {
            existing.platform = peer.platform;
          }
        }
      }
    }

    addAll(_allPeersLoader.peers);
    addAll(gFFI.abModel.allPeers());
    addAll(gFFI.groupModel.peers);
    addAll(gFFI.favoritePeersModel.peers);
    addAll(gFFI.recentPeersModel.peers);
    return byId.values.toList();
  }

  String _departmentOf(Peer peer) {
    if (peer.device_group_name.trim().isNotEmpty) {
      return peer.device_group_name.trim();
    }
    if (peer.tags.isNotEmpty) {
      return peer.tags.first.toString();
    }
    return 'Geral';
  }

  List<String> _departments(List<Peer> peers) {
    final set = <String>{};
    for (final p in peers) {
      final dept = _departmentOf(p);
      if (dept.isNotEmpty) {
        set.add(dept);
      }
    }
    final sorted = set.toList()..sort();
    return ['Todos', ...sorted];
  }

  String _osBadgeLabel() {
    if (Platform.isWindows) return 'Windows';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) return 'Linux';
    return 'Desktop';
  }

  String _peerTitle(Peer peer) {
    if (peer.alias.trim().isNotEmpty) return peer.alias.trim();
    if (peer.hostname.trim().isNotEmpty) return peer.hostname.trim();
    if (peer.username.trim().isNotEmpty) return peer.username.trim();
    return formatID(peer.id);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: SpbimTheme.canvasBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          widget.systemNotices,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSidebar(context),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildWorkspaceHeader(context),
                      Expanded(
                        child: Obx(() => _buildActiveContent(context)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- sidebar --

  Widget _buildSidebar(BuildContext context) {
    final peers = _mergedPeers();
    final deptCount = (_departments(peers).length - 1).clamp(0, 999);
    final favCount = gFFI.favoritePeersModel.peers.length;

    return Container(
      width: 236,
      color: SpbimTheme.sidebarBg,
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildBrandLockup(),
          const SizedBox(height: 14),
          _buildUserProfileCard(),
          const SizedBox(height: 16),
          _buildNavItem(
            section: SpbimNavSection.overview,
            icon: Icons.grid_view_rounded,
            label: 'Visão Geral',
            count: peers.length,
          ),
          _buildNavItem(
            section: SpbimNavSection.departments,
            icon: Icons.apartment_rounded,
            label: 'Departamentos',
            count: deptCount,
          ),
          _buildNavItem(
            section: SpbimNavSection.favorites,
            icon: Icons.star_outline_rounded,
            label: 'Favoritos',
            count: favCount,
          ),
          _buildNavItem(
            section: SpbimNavSection.recent,
            icon: Icons.history_rounded,
            label: 'Histórico',
          ),
          _buildNavItem(
            section: SpbimNavSection.transfers,
            icon: Icons.folder_copy_outlined,
            label: 'Transferências',
          ),
          if (!bind.isDisableSettings())
            _buildActionNavItem(
              icon: Icons.tune_rounded,
              label: 'Configurações',
              onTap: () => DesktopTabPage.onAddSetting(),
            ),
          const Spacer(),
          _buildTunnelCard(),
        ],
      ),
    );
  }

  Widget _buildBrandLockup() {
    return Container(
      padding: const EdgeInsets.only(bottom: 14),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0x14FFFFFF)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: BrandConfig.iconTileBg,
                  borderRadius: BorderRadius.circular(10),
                  border: BrandConfig.isPrisma
                      ? Border.all(color: BrandConfig.iconTileBorder)
                      : null,
                ),
                child: loadIcon(26),
              ),
              if (BrandConfig.iconCaption.isNotEmpty) ...[
                const SizedBox(height: 4),
                const Text(
                  BrandConfig.iconCaption,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFA5B4FC),
                    letterSpacing: 0.3,
                    height: 1.0,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  BrandConfig.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  BrandConfig.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: SpbimTheme.sidebarMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserProfileCard() {
    return Obx(() {
      final logged = gFFI.userModel.isLogin;
      final name = logged ? gFFI.userModel.displayNameOrUserName : 'Entrar na conta';
      final subtitle =
          logged ? BrandConfig.accountConnectedLabel : 'Clique para autenticar';
      final initial = logged && name.isNotEmpty
          ? name.substring(0, 1).toUpperCase()
          : BrandConfig.avatarFallbackInitial;

      return InkWell(
        onTap: logged ? null : loginDialog,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            color: BrandConfig.userCardBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: const Color(0x14FFFFFF)),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: SpbimTheme.brandGradient,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SpbimTheme.sidebarMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildNavItem({
    required SpbimNavSection section,
    required IconData icon,
    required String label,
    int? count,
  }) {
    return Obx(() {
      final active = _section.value == section;
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: InkWell(
          onTap: () => _section.value = section,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              gradient: active ? BrandConfig.navActiveGradient : null,
              border: Border.all(
                color: active ? BrandConfig.navActiveBorder : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: active ? Colors.white : SpbimTheme.sidebarMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? Colors.white : const Color(0xFF9BA5BC),
                    ),
                  ),
                ),
                if (count != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x14FFFFFF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFCBD5E1),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildActionNavItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 17, color: SpbimTheme.sidebarMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF9BA5BC),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTunnelCard() {
    return Obx(() {
      final st = stateGlobal.svcStatus.value;
      final isReady = st == SvcStatus.ready;
      final isConnecting = st == SvcStatus.connecting;
      final dotColor = isReady
          ? const Color(0xFF34D399)
          : (isConnecting ? const Color(0xFFFBBF24) : const Color(0xFFFB7185));
      final statusTitle = isReady
          ? 'Túnel Seguro Ativo'
          : (isConnecting ? 'Conectando ao servidor...' : 'Túnel desconectado');

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isReady ? const Color(0x1434D399) : const Color(0x14FBBF24),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isReady ? const Color(0x3334D399) : const Color(0x33FBBF24),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    statusTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isReady
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              _serverHostLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: SpbimTheme.sidebarMuted,
              ),
            ),
          ],
        ),
      );
    });
  }

  // -------------------------------------------------------------- workspace --

  Widget _buildWorkspaceHeader(BuildContext context) {
    return Obx(() {
      String title = 'Painel de Acesso Rápido';
      String subtitle =
          'Conecte em estações autorizadas ou compartilhe seu ID de suporte';
      switch (_section.value) {
        case SpbimNavSection.overview:
          break;
        case SpbimNavSection.departments:
          title = 'Departamentos e Dispositivos';
          subtitle = BrandConfig.departmentsSubtitle;
          break;
        case SpbimNavSection.favorites:
          title = 'Estações Favoritas';
          subtitle = 'Acesso direto aos computadores marcados como favoritos';
          break;
        case SpbimNavSection.recent:
          title = 'Histórico de Sessões';
          subtitle = 'Computadores acessados recentemente nesta máquina';
          break;
        case SpbimNavSection.transfers:
          title = 'Transferência de Arquivos';
          subtitle = 'Abra sessões diretas de envio e recebimento de arquivos';
          break;
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: SpbimTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: SpbimTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
            _headerPill(bind.mainGetAppNameSync()),
            const SizedBox(width: 8),
            _headerPill(_osBadgeLabel()),
          ],
        ),
      );
    });
  }

  Widget _headerPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: SpbimTheme.cardBorder),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: SpbimTheme.ink,
        ),
      ),
    );
  }

  Widget _buildActiveContent(BuildContext context) {
    switch (_section.value) {
      case SpbimNavSection.overview:
        return _buildOverviewBento(context);
      case SpbimNavSection.departments:
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: SpbimTheme.bentoCard(),
            child: const AddressBook(),
          ),
        );
      case SpbimNavSection.favorites:
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: SpbimTheme.bentoCard(),
            child: FavoritePeersView(),
          ),
        );
      case SpbimNavSection.recent:
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: SpbimTheme.bentoCard(),
            child: RecentPeersView(),
          ),
        );
      case SpbimNavSection.transfers:
        return _buildTransfersView(context);
    }
  }

  Widget _buildOverviewBento(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 115,
                child: _buildConnectCard(context),
              ),
              if (!isOutgoingOnly) ...[
                const SizedBox(width: 16),
                Expanded(
                  flex: 85,
                  child: _buildReceiveSupportCard(context),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _buildStationsTableCard(context),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectCard(BuildContext context) {
    return Container(
      decoration: SpbimTheme.bentoCard(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 4,
            decoration: const BoxDecoration(gradient: SpbimTheme.brandGradient),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Conectar Agora',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: SpbimTheme.ink,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: SpbimTheme.brandGradient,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Acesso Direto',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: RawAutocomplete<Peer>(
                        optionsBuilder: (TextEditingValue textValue) {
                          final q = textValue.text.trim().toLowerCase();
                          if (q.isEmpty) {
                            _autocompleteOpts = const Iterable<Peer>.empty();
                            return _autocompleteOpts;
                          }
                          final qNoSpace = q.replaceAll(' ', '');
                          _autocompleteOpts = _mergedPeers().where((peer) =>
                              peer.id.toLowerCase().contains(qNoSpace) ||
                              peer.alias.toLowerCase().contains(q) ||
                              peer.hostname.toLowerCase().contains(q) ||
                              peer.username.toLowerCase().contains(q));
                          return _autocompleteOpts;
                        },
                        displayStringForOption: (Peer p) => formatID(p.id),
                        onSelected: (Peer option) {
                          setState(() {
                            _idController.id = option.id;
                          });
                        },
                        fieldViewBuilder: (context, fieldController, focusNode,
                            onFieldSubmitted) {
                          if (fieldController.text != _idController.text &&
                              _idController.text.isNotEmpty &&
                              fieldController.text.isEmpty) {
                            fieldController.text = _idController.text;
                          }
                          return TextField(
                            controller: fieldController,
                            focusNode: focusNode,
                            inputFormatters: [IDTextInputFormatter()],
                            style: const TextStyle(
                              fontSize: 14,
                              color: SpbimTheme.ink,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'Digite o ID remoto ou nome da máquina...',
                              hintStyle: const TextStyle(
                                color: SpbimTheme.muted,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w400,
                              ),
                              filled: true,
                              fillColor: SpbimTheme.fieldBg,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                    color: SpbimTheme.fieldBorder),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                    color: SpbimTheme.blue, width: 1.5),
                              ),
                            ),
                            onChanged: (v) {
                              _idController.id = v;
                            },
                            onSubmitted: (v) {
                              _triggerConnect(v);
                            },
                          );
                        },
                        optionsViewBuilder: (context, onSelected, options) {
                          final list = options.take(6).toList();
                          if (list.isEmpty) return const SizedBox.shrink();
                          return Align(
                            alignment: Alignment.topLeft,
                            child: Material(
                              elevation: 6,
                              borderRadius: BorderRadius.circular(10),
                              color: Colors.white,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                    maxHeight: 220, maxWidth: 380),
                                child: ListView.builder(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  shrinkWrap: true,
                                  itemCount: list.length,
                                  itemBuilder: (ctx, i) {
                                    final p = list[i];
                                    return ListTile(
                                      dense: true,
                                      title: Text(
                                        _peerTitle(p),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                          color: SpbimTheme.ink,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${formatID(p.id)} • ${_departmentOf(p)}',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onTap: () => onSelected(p),
                                    );
                                  },
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    SpbimGradientButton(
                      label: 'Conectar',
                      onPressed: () => _triggerConnect(_idController.text),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _modeChip('Controle Completo', _ConnectMode.control),
                    _modeChip('Gerenciador de Arquivos', _ConnectMode.files),
                    _modeChip('Terminal', _ConnectMode.terminal),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeChip(String label, _ConnectMode mode) {
    final active = _connectMode == mode;
    return InkWell(
      onTap: () => setState(() => _connectMode = mode),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? BrandConfig.chipActiveBg : const Color(0xFFF1F4F9),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? SpbimTheme.blue : SpbimTheme.muted,
          ),
        ),
      ),
    );
  }

  Widget _buildReceiveSupportCard(BuildContext context) {
    return Container(
      decoration: SpbimTheme.bentoCard(),
      padding: const EdgeInsets.all(18),
      child: ChangeNotifierProvider.value(
        value: gFFI.serverModel,
        child: Consumer<ServerModel>(
          builder: (context, model, _) {
            final idText = model.serverId.text;
            final rawPass = model.serverPasswd.text;
            final shownPass = _hidePassword ? '••••••••' : rawPass;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Receber Suporte',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: SpbimTheme.ink,
                      ),
                    ),
                    Obx(() {
                      final ready =
                          stateGlobal.svcStatus.value == SvcStatus.ready;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: ready
                              ? SpbimTheme.okSoft
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          ready ? '● Serviço Ativo' : '● Conectando',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: ready ? SpbimTheme.ok : SpbimTheme.warn,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F8FC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: SpbimTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'ID desta estação',
                              style: TextStyle(
                                  fontSize: 11, color: SpbimTheme.muted),
                            ),
                            Text(
                              idText,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: SpbimTheme.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _smallWhiteBtn('Copiar ID', () {
                        Clipboard.setData(ClipboardData(text: idText));
                        showToast(translate('Copied'));
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F8FC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: SpbimTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Senha temporária',
                              style: TextStyle(
                                  fontSize: 11, color: SpbimTheme.muted),
                            ),
                            Text(
                              shownPass,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: SpbimTheme.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _smallWhiteBtn(
                        _hidePassword ? 'Mostrar' : 'Ocultar',
                        () => setState(() => _hidePassword = !_hidePassword),
                      ),
                      const SizedBox(width: 6),
                      _smallWhiteBtn(
                        'Renovar',
                        () => bind.mainUpdateTemporaryPassword(),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _smallWhiteBtn(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: SpbimTheme.fieldBorder),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: SpbimTheme.ink,
          ),
        ),
      ),
    );
  }

  Widget _buildStationsTableCard(BuildContext context) {
    final allPeers = _mergedPeers();
    final depts = _departments(allPeers);
    if (!depts.contains(_selectedDepartment)) {
      _selectedDepartment = 'Todos';
    }
    final filtered = _selectedDepartment == 'Todos'
        ? allPeers
        : allPeers
            .where((p) => _departmentOf(p) == _selectedDepartment)
            .toList();

    return Container(
      decoration: SpbimTheme.bentoCard(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'Estações da Equipe',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: SpbimTheme.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: depts.map((dept) {
                      final active = dept == _selectedDepartment;
                      final count = dept == 'Todos'
                          ? allPeers.length
                          : allPeers
                              .where((p) => _departmentOf(p) == dept)
                              .length;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: () =>
                              setState(() => _selectedDepartment = dept),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: active
                                  ? SpbimTheme.ink
                                  : const Color(0xFFF4F6FA),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$dept ($count)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: active ? Colors.white : SpbimTheme.muted,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Atualizar estações',
                onPressed: () async {
                  bind.mainLoadRecentPeers();
                  bind.mainLoadFavPeers();
                  if (gFFI.userModel.isLogin) {
                    await gFFI.abModel.pullAb(
                        force: ForcePullAb.listAndCurrent, quiet: false);
                    await gFFI.groupModel.pull();
                  }
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.refresh_rounded,
                    size: 19, color: SpbimTheme.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: SpbimTheme.cardBorder)),
            ),
            child: const Row(
              children: [
                Expanded(
                    flex: 3,
                    child: Text('ESTAÇÃO',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SpbimTheme.muted))),
                Expanded(
                    flex: 2,
                    child: Text('DEPARTAMENTO',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SpbimTheme.muted))),
                Expanded(
                    flex: 2,
                    child: Text('SISTEMA',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SpbimTheme.muted))),
                Expanded(
                    flex: 2,
                    child: Text('ID REMOTO',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SpbimTheme.muted))),
                Expanded(
                    flex: 2,
                    child: Text('STATUS',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SpbimTheme.muted))),
                SizedBox(
                    width: 170,
                    child: Text('AÇÕES',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SpbimTheme.muted))),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.devices_other_rounded,
                            size: 34, color: SpbimTheme.muted),
                        const SizedBox(height: 8),
                        Text(
                          gFFI.userModel.isLogin
                              ? 'Nenhuma estação encontrada neste filtro.'
                              : BrandConfig.loginOrConnectHint,
                          style: const TextStyle(
                              fontSize: 13, color: SpbimTheme.muted),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(
                        height: 1, color: Color(0xFFEFF2F7)),
                    itemBuilder: (context, index) =>
                        _buildStationRow(filtered[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStationRow(Peer peer) {
    final osLabel =
        peer.platform.trim().isNotEmpty ? peer.platform.trim() : 'Desktop';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              _peerTitle(peer),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: SpbimTheme.ink,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _departmentOf(peer),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: SpbimTheme.ink),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F4F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  osLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatID(peer.id),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                color: SpbimTheme.ink,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: peer.online
                      ? SpbimTheme.okSoft
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  peer.online ? '● Online' : '○ Offline',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: peer.online ? SpbimTheme.ok : const Color(0xFF64748B),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 170,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                InkWell(
                  onTap: () => _triggerConnect(peer.id,
                      overrideMode: _ConnectMode.control),
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: BrandConfig.rowConnectBg,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: BrandConfig.rowConnectBorder),
                    ),
                    child: const Text(
                      'Conectar',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: SpbimTheme.blue,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _smallWhiteBtn(
                  'Arquivos',
                  () => _triggerConnect(peer.id,
                      overrideMode: _ConnectMode.files),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransfersView(BuildContext context) {
    final peers = _mergedPeers();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: SpbimTheme.bentoCard(),
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _transferIdController,
                    inputFormatters: [IDTextInputFormatter()],
                    decoration: InputDecoration(
                      hintText:
                          'ID da estação para abrir gerenciador de arquivos...',
                      filled: true,
                      fillColor: SpbimTheme.fieldBg,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide:
                            const BorderSide(color: SpbimTheme.fieldBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide:
                            const BorderSide(color: SpbimTheme.blue, width: 1.5),
                      ),
                    ),
                    onSubmitted: (v) =>
                        _triggerConnect(v, overrideMode: _ConnectMode.files),
                  ),
                ),
                const SizedBox(width: 12),
                SpbimGradientButton(
                  label: 'Abrir Transferência',
                  icon: Icons.folder_open_rounded,
                  onPressed: () => _triggerConnect(
                    _transferIdController.text,
                    overrideMode: _ConnectMode.files,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: SpbimTheme.bentoCard(),
              padding: const EdgeInsets.all(18),
              child: peers.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhuma estação listada. Informe o ID acima para transferir arquivos.',
                        style: TextStyle(color: SpbimTheme.muted),
                      ),
                    )
                  : ListView.separated(
                      itemCount: peers.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: Color(0xFFEFF2F7)),
                      itemBuilder: (_, idx) {
                        final p = peers[idx];
                        return ListTile(
                          title: Text(
                            _peerTitle(p),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: SpbimTheme.ink),
                          ),
                          subtitle: Text(
                              '${formatID(p.id)} • ${_departmentOf(p)}'),
                          trailing: _smallWhiteBtn(
                            'Transferir Arquivos',
                            () => _triggerConnect(p.id,
                                overrideMode: _ConnectMode.files),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
