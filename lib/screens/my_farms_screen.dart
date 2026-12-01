part of '../main.dart';

Future<bool> _confirmFarmDeletion(
  BuildContext context,
  Map<String, dynamic> farm,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this farm?'),
        content: Text(
          farm['_local_only'] == true
              ? 'Delete "${farm['farm_name'] ?? 'Farm'}" and its pending boundary from this device?'
              : 'Permanently delete "${farm['farm_name'] ?? 'Farm'}" and its saved boundary? Past analyses and analyst reviews will remain in History. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete farm'),
          ),
        ],
      ),
    ) ==
    true;

String _farmReviewLabel(dynamic value) => switch ('$value'.toLowerCase()) {
  'pending' => 'Pending Review',
  'verified' || 'approved' => 'Approved',
  'rejected' => 'Rejected',
  'null' ||
  '' ||
  'draft' ||
  'not_submitted' ||
  'unsubmitted' => 'Not Submitted',
  _ => '$value',
};

class MyFarmsPage extends StatefulWidget {
  final AnalysisState state;
  final VoidCallback? onAnalyzed;
  const MyFarmsPage({super.key, required this.state, this.onAnalyzed});
  @override
  State<MyFarmsPage> createState() => _MyFarmsPageState();
}

class _MyFarmsPageState extends State<MyFarmsPage> {
  String _search = '', _filter = 'All Farms';
  bool _loading = true;
  String? _error;
  bool _deleting = false;
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> get _visibleFarms => widget.state.farms
      .where(
        (f) =>
            '${f['farm_name']} ${f['location_name']}'.toLowerCase().contains(
              _search,
            ) &&
            (_filter == 'All Farms' ||
                (_filter == 'Analyzed') ==
                    ((analysisNumber(f['analysis_count']) ?? 0) > 0)),
      )
      .toList();
  @override
  void initState() {
    super.initState();
    widget.state.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(force: false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    widget.state.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {
        if (widget.state.farmsLoaded) _loading = false;
      });
    }
  }

  void _onAnalyzed() {
    if (widget.onAnalyzed != null) {
      widget.onAnalyzed!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _load({bool force = true}) async {
    if (mounted) {
      setState(() {
        _loading = !widget.state.farmsLoaded;
        _error = null;
      });
    }
    try {
      if (force) {
        await widget.state.refreshFarms();
      } else {
        await widget.state.refreshFarmsIfStale();
      }
      if (mounted) setState(() => _error = widget.state.farmsError);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> farm, {String? action}) async {
    if (farm['_local_only'] == true) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LocalFarmPage(state: widget.state, farm: farm),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    widget.state.focusFarm(farm);
    final analyzed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FarmDetailsPage(
          state: widget.state,
          farm: farm,
          initialAction: action,
        ),
      ),
    );
    if (!mounted) return;
    if (analyzed == true && !widget.state.analysisMinimized) _onAnalyzed();
    await _load();
  }

  Future<void> _analyzeFarm(Map<String, dynamic> farm) async {
    if (farm['_local_only'] == true) {
      await _open(farm);
      return;
    }
    if (widget.state.loading) return;
    setState(() => _error = null);
    final error = await widget.state.analyzeSavedFarm(farm);
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
    } else {
      if (!widget.state.analysisMinimized) _onAnalyzed();
    }
  }

  Future<void> _deleteFarm(Map<String, dynamic> farm) async {
    if (!await _confirmFarmDeletion(context, farm) || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.state.deleteFarm(farm);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Farm deleted.')));
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GeoSafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            GeoSustainHeader(
              title: 'My Farms',
              state: widget.state,
              showNotifications: false,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GeoHeaderAction(
                    tooltip: 'Create a farm',
                    accent: true,
                    onPressed: () => showLandMethodPicker(
                      context,
                      widget.state,
                      _onAnalyzed,
                    ),
                    icon: Icons.add,
                  ),
                ],
              ),
            ),
            const FarmBanner(
              'Manage Your Farms',
              'View, edit, and analyze your saved farm areas. Create a new boundary or analyze an existing area anytime.',
            ),
            PlantingMonthPicker(state: widget.state),
            if (widget.state.offlineWorkspace ||
                widget.state.pendingFarmCount > 0)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.state.offlineWorkspace
                            ? 'Offline workspace'
                            : 'Device farm sync',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${widget.state.pendingFarmCount} pending farms. GPS works offline; map tiles and analysis need internet. Sync does not start an analysis.',
                      ),
                      FilledButton.icon(
                        onPressed: widget.state.syncingFarms
                            ? null
                            : () async {
                                try {
                                  await widget.state.syncPendingFarms();
                                  await _load();
                                } catch (error) {
                                  if (mounted) {
                                    setState(
                                      () =>
                                          _error = friendlyErrorMessage(error),
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.sync),
                        label: Text(
                          widget.state.syncingFarms ? 'Syncing…' : 'Sync now',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ReferenceAction(
                    'Create a Farm Boundary',
                    'Walk your perimeter with live GPS.',
                    Icons.directions_walk,
                    () => openLandMethod(
                      context,
                      widget.state,
                      true,
                      _onAnalyzed,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: ReferenceAction(
                    'Analyze Land Using a Polygon',
                    'Outline an area and explore crop suitability.',
                    Icons.edit_square,
                    () => openLandMethod(
                      context,
                      widget.state,
                      false,
                      _onAnalyzed,
                    ),
                    blue: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  'Saved Farms',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                DropdownButton<String>(
                  value: _filter,
                  items: [
                    for (final f in ['All Farms', 'Not analyzed', 'Analyzed'])
                      DropdownMenuItem(value: f, child: Text(f)),
                  ],
                  onChanged: (v) => setState(() => _filter = v!),
                ),
              ],
            ),
            const Text('Your boundaries, results, and review updates.'),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  labelText: 'Search farms',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _search = '');
                          },
                        ),
                ),
                onChanged: (v) => setState(() => _search = v.toLowerCase()),
              ),
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) _MappingNotice(_error!),
            if (!_loading && _error == null && widget.state.farms.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No farms saved yet. Walk or draw your first boundary above.',
                  ),
                ),
              ),
            if (!_loading &&
                _error == null &&
                widget.state.farms.isNotEmpty &&
                _visibleFarms.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No matching farms. Try another name or change the filter.',
                  ),
                ),
              ),
            for (final farm in _visibleFarms)
              GeoFarmCard(
                farm: farm,
                busy:
                    widget.state.loading ||
                    _deleting ||
                    widget.state.syncingFarms,
                onOpen: () => _open(farm),
                onAnalyze: () => _analyzeFarm(farm),
                onResults: () => _open(farm, action: 'results'),
                onEdit: () => _open(farm, action: 'edit'),
                onEditBoundary: () => _open(farm, action: 'boundary'),
                onArchive: () => _open(farm, action: 'archive'),
                onDelete: () => _deleteFarm(farm),
              ),
          ],
        ),
      ),
    ),
  );
}

class FarmDetailsPage extends StatefulWidget {
  final AnalysisState state;
  final Map<String, dynamic> farm;
  final String? initialAction;
  const FarmDetailsPage({
    super.key,
    required this.state,
    required this.farm,
    this.initialAction,
  });
  @override
  State<FarmDetailsPage> createState() => FarmDetailsPageState();
}

class FarmDetailsPageState extends State<FarmDetailsPage> {
  bool _busy = false, _loading = true;
  int _loadGeneration = 0;
  String? _notice;
  late Map<String, dynamic> _farm;
  List<Map<String, dynamic>> _records = [];
  bool _recordsLoaded = false;
  bool _initialActionOpened = false;
  @override
  void initState() {
    super.initState();
    _farm = Map.of(widget.farm);
    _records = widget.state.historyRecords
        .where(
          (record) =>
              '${record['farm_id']}' == '${_farm['id']}' &&
              widget.state._ownsRecord(record),
        )
        .map((record) => Map<String, dynamic>.from(record))
        .toList();
    _recordsLoaded = widget.state.historyLoaded;
    widget.state.addListener(_refresh);
    if (widget.initialAction == 'boundary') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editBoundary();
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialAction());
    _load().then((_) => _openInitialAction());
  }

  void _openInitialAction() {
    if (!mounted || _initialActionOpened) return;
    switch (widget.initialAction) {
      case 'edit':
        _initialActionOpened = true;
        _editDetails();
        return;
      case 'archive':
        _initialActionOpened = true;
        _archive();
        return;
      case 'results' when _analyses.isNotEmpty:
        _initialActionOpened = true;
        _openResult(_analyses.first);
        return;
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final request = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = !_recordsLoaded;
        _notice = null;
      });
    }
    final epoch = widget.state._sessionEpoch;
    final farmId = int.parse('${_farm['id']}');
    final farmRequest = () async {
      try {
        final freshFarm = await widget.state.api.getFarm(farmId);
        if (!mounted ||
            epoch != widget.state._sessionEpoch ||
            request != _loadGeneration) {
          return;
        }
        if ('${freshFarm['id']}' != '${_farm['id']}') {
          throw const FormatException(
            'The farm could not be verified. Refresh and try again.',
          );
        }
        setState(() => _farm = Map<String, dynamic>.from(freshFarm));
      } catch (error) {
        if (mounted &&
            epoch == widget.state._sessionEpoch &&
            request == _loadGeneration) {
          setState(() => _notice = friendlyErrorMessage(error));
        }
      }
    }();
    final historyRequest = () async {
      try {
        final records = await widget.state.api.getFarmHistory(farmId);
        if (!mounted ||
            epoch != widget.state._sessionEpoch ||
            request != _loadGeneration) {
          return;
        }
        setState(() {
          _records = records
              .map((r) => Map<String, dynamic>.from(r as Map))
              .where((r) => widget.state._ownsRecord(r))
              .toList();
          _recordsLoaded = true;
        });
      } catch (error) {
        if (mounted &&
            epoch == widget.state._sessionEpoch &&
            request == _loadGeneration) {
          setState(() => _notice = friendlyErrorMessage(error));
        }
      } finally {
        if (mounted &&
            epoch == widget.state._sessionEpoch &&
            request == _loadGeneration) {
          setState(() => _loading = false);
        }
      }
    }();
    await Future.wait([farmRequest, historyRequest]);
  }

  List<Map<String, dynamic>> get _analyses => newestAnalysisRecords(
    _records.where(
      (record) =>
          '${record['farm_id']}' == '${_farm['id']}' &&
          analysisIsCompleted(record),
    ),
  );

  Future<void> _analyze() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    final error = await widget.state.analyzeSavedFarm(_farm);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = error;
    });
    if (error == null && !widget.state.analysisMinimized) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _openResult(Map<String, dynamic> record) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await widget.state.selectAnalysis(record);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = error;
    });
    if (error == null) Navigator.pop(context, true);
  }

  Future<void> _editDetails() async {
    final name = TextEditingController(text: '${_farm['farm_name'] ?? ''}');
    final location = TextEditingController(
      text: '${_farm['location_name'] ?? ''}',
    );
    final formKey = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit farm details'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Farm name'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a farm name.'
                      : null,
                ),
                TextFormField(
                  controller: location,
                  maxLength: 250,
                  decoration: const InputDecoration(
                    labelText: 'Location description',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final newName = name.text.trim(), newLocation = location.text.trim();
    // The route retains its text fields during the dismissal animation.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    name.dispose();
    location.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.state.api
          .updateFarm(int.parse('${_farm['id']}'), {
            'farm_name': newName,
            'location_name': newLocation,
            'expected_boundary_version': _farm['boundary_version'],
          });
      _farm = {..._farm, ...updated};
      widget.state.replaceFarms(
        widget.state.farms
            .map((f) => '${f['id']}' == '${_farm['id']}' ? _farm : f)
            .toList(),
      );
    } catch (error) {
      if (error is ApiException && error.statusCode == 409) {
        try {
          final fresh = await widget.state.api.getFarm(
            int.parse('${_farm['id']}'),
          );
          if (mounted) {
            setState(() {
              _farm = fresh;
              _notice =
                  'Another edit was saved. The farm has been reloaded; review it and edit again.';
            });
          }
        } catch (_) {
          if (mounted) {
            setState(
              () => _notice =
                  'Another edit was saved. Reload the farm before editing again.',
            );
          }
        }
      } else if (mounted) {
        setState(() => _notice = friendlyErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editBoundary() async {
    if (_busy) return;
    _loadGeneration++;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PolygonDrawingPage(
          state: widget.state,
          farmToEdit: Map<String, dynamic>.from(_farm),
        ),
      ),
    );
    if (!mounted) return;
    if (saved != true) {
      unawaited(_load());
      return;
    }
    final updated = widget.state.selectedFarm;
    if (updated == null || '${updated['id']}' != '${_farm['id']}') {
      unawaited(_load());
      return;
    }
    setState(() {
      _farm = Map<String, dynamic>.from(updated);
      _loading = false;
      _notice = 'Boundary saved. Run a new analysis for the corrected area.';
    });
  }

  Future<void> _archive() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive this farm?'),
        content: const Text(
          'The farm will be hidden from My Farms. Its past analyses and analyst reviews remain in History.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.state.api.updateFarm(int.parse('${_farm['id']}'), {
        'is_archived': true,
        'expected_boundary_version': _farm['boundary_version'],
      });
      widget.state.replaceFarms(
        widget.state.farms
            .where((f) => '${f['id']}' != '${_farm['id']}')
            .toList(),
      );
      if (mounted) {
        setState(() => _busy = false);
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _notice = friendlyErrorMessage(error);
        });
      }
    }
  }

  Future<void> _delete() async {
    if (!await _confirmFarmDeletion(context, _farm) || !mounted) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await widget.state.deleteFarm(_farm);
      if (mounted) {
        setState(() => _busy = false);
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) setState(() => _notice = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = FarmGeometry.fromPayload(_farm['polygon']);
    final analyses = _analyses;
    final latest = analyses.firstOrNull;
    return PopScope<bool>(
      canPop: !_busy || widget.state.loading,
      child: Scaffold(
        appBar: GeoSustainHeader(
          title: 'Farm Details',
          embedded: false,
          nested: true,
          state: widget.state,
          trailing: PopupMenuButton<String>(
            enabled: !_busy,
            tooltip: 'Farm actions',
            onSelected: (action) {
              if (action == 'refresh') _load();
              if (action == 'edit') _editDetails();
              if (action == 'boundary') _editBoundary();
              if (action == 'archive') _archive();
              if (action == 'delete') _delete();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'refresh', child: Text('Refresh')),
              PopupMenuItem(value: 'edit', child: Text('Edit farm details')),
              PopupMenuItem(value: 'boundary', child: Text('Edit boundary')),
              PopupMenuItem(value: 'archive', child: Text('Archive farm')),
              PopupMenuItem(value: 'delete', child: Text('Delete farm')),
            ],
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF5FCF7), Color(0xFFDDF4E2)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: Color(0xFFD6F2DF),
                          child: Icon(Icons.eco, color: green),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_farm['farm_name'] ?? 'Farm'}',
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF20382C),
                                ),
                              ),
                              if ('${_farm['owner_display_name'] ?? ''}'
                                  .isNotEmpty)
                                Text('Owner: ${_farm['owner_display_name']}'),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          label: Text(analysisAreaText(_farm)),
                          avatar: const Icon(Icons.crop_free, size: 16),
                        ),
                        if ('${_farm['location_name'] ?? ''}'.isNotEmpty)
                          Chip(
                            label: Text('${_farm['location_name']}'),
                            avatar: const Icon(
                              Icons.location_on_outlined,
                              size: 16,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_notice != null) _MappingNotice(_notice!),
              if (!_loading && _recordsLoaded && analyses.isEmpty)
                const Text(
                  'Not analyzed yet',
                  style: TextStyle(color: Colors.black54),
                ),
              if (!farmCanAnalyze(_farm))
                const _MappingNotice(
                  'This boundary is outside supported analysis coverage.',
                ),
              if (points.isNotEmpty)
                _BoundaryMap(
                  key: ValueKey('${_farm['id']}-${_farm['boundary_version']}'),
                  points: points,
                )
              else
                const _MappingNotice('This farm has no readable boundary.'),
              const SizedBox(height: 12),
              if (_loading || _busy) const LinearProgressIndicator(),
              PlantingMonthPicker(
                state: widget.state,
                enabled: !_busy && !widget.state.loading,
              ),
              if (_busy && widget.state.loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(widget.state.loadingMessage),
                ),
              FilledButton.icon(
                onPressed:
                    _busy ||
                        widget.state.loading ||
                        points.isEmpty ||
                        !farmCanAnalyze(_farm)
                    ? null
                    : _analyze,
                icon: const Icon(Icons.analytics_outlined),
                label: Text(
                  _busy
                      ? 'Please wait…'
                      : widget.state.analysisPending &&
                            widget.state.selectedFarmId ==
                                int.tryParse('${_farm['id']}')
                      ? 'Check analysis'
                      : 'Analyze This Farm',
                ),
              ),
              if (latest != null)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _openResult(latest),
                  icon: const Icon(Icons.assessment_outlined),
                  label: const Text('Latest results'),
                ),
              if (points.isNotEmpty &&
                  FarmGeometry.areaSquareMetres(points) < 100)
                const ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Small boundary · limited detail',
                    style: TextStyle(fontSize: 13),
                  ),
                  children: [
                    Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'This boundary is smaller than a 10 m satellite pixel. Results may describe surrounding land. Check the boundary and verify conditions on site.',
                      ),
                    ),
                  ],
                ),
              if (analyses.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text(
                  'Previous analyses',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                for (final record in analyses)
                  AnalysisHistoryRow(
                    record: record,
                    onTap: _busy ? null : () => _openResult(record),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
