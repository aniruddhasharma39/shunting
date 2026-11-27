import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';
import '../services/api_service.dart';
import '../services/user_session.dart';

class YardSetupScreen extends StatefulWidget {
  const YardSetupScreen({super.key});

  @override
  State<YardSetupScreen> createState() => _YardSetupScreenState();
}

class _YardSetupScreenState extends State<YardSetupScreen> {
  // Comprehensive Indian Railways Zone-to-Division Hierarchy
  static const Map<String, List<String>> _railwayHierarchy = {
    'North Western Railway (NWR)': [
      'Jaipur Division',
      'Ajmer Division',
      'Bikaner Division',
      'Jodhpur Division',
    ],
    'Northern Railway (NR)': [
      'Delhi Division',
      'Ambala Division',
      'Firozpur Division',
      'Lucknow NR Division',
      'Moradabad Division',
    ],
    'North Central Railway (NCR)': [
      'Prayagraj Division',
      'Jhansi Division',
      'Agra Division',
    ],
    'Western Railway (WR)': [
      'Mumbai Central Division',
      'Vadodara Division',
      'Ratlam Division',
      'Ahmedabad Division',
      'Rajkot Division',
      'Bhavnagar Division',
    ],
    'West Central Railway (WCR)': [
      'Jabalpur Division',
      'Bhopal Division',
      'Kota Division',
    ],
    'Central Railway (CR)': [
      'Mumbai CSMT Division',
      'Bhusawal Division',
      'Nagpur CR Division',
      'Pune Division',
      'Solapur Division',
    ],
    'Eastern Railway (ER)': [
      'Howrah Division',
      'Sealdah Division',
      'Asansol Division',
      'Malda Division',
    ],
    'East Central Railway (ECR)': [
      'Danapur Division',
      'Dhanbad Division',
      'Pt. Deen Dayal Upadhyaya Division',
      'Samastipur Division',
      'Sonpur Division',
    ],
    'East Coast Railway (ECoR)': [
      'Khurda Road Division',
      'Sambalpur Division',
      'Waltair Division',
    ],
    'Southern Railway (SR)': [
      'Chennai Division',
      'Tiruchchirappalli Division',
      'Madurai Division',
      'Palakkad Division',
      'Salem Division',
      'Thiruvananthapuram Division',
    ],
    'South Central Railway (SCR)': [
      'Secunderabad Division',
      'Hyderabad Division',
      'Vijayawada Division',
      'Guntakal Division',
      'Guntur Division',
      'Nanded Division',
    ],
    'South Eastern Railway (SER)': [
      'Adra Division',
      'Chakradharpur Division',
      'Kharagpur Division',
      'Ranchi Division',
    ],
    'South East Central Railway (SECR)': [
      'Bilaspur Division',
      'Raipur Division',
      'Nagpur SECR Division',
    ],
    'South Western Railway (SWR)': [
      'Hubballi Division',
      'Bengaluru Division',
      'Mysuru Division',
    ],
    'Northeast Frontier Railway (NFR)': [
      'Katihar Division',
      'Alipurduar Division',
      'Rangiya Division',
      'Lumding Division',
      'Tinsukia Division',
    ],
    'North Eastern Railway (NER)': [
      'Izzatnagar Division',
      'Lucknow NER Division',
      'Varanasi Division',
    ],
  };

  // Standard Railway Line Types
  static const List<String> _railwayLineTypes = [
    'Pit Line',
    'Stabling Line',
    'Sick Line',
    'Main Line',
    'Loop Line',
    'Washing Line',
    'Level Crossing (LC) Gate Line',
    'Reception Line',
    'Departure Line',
    'Engine Escape Line',
    'Shunting / Siding Line',
  ];

  static IconData _getLineTypeIcon(String lineType) {
    switch (lineType) {
      case 'Sick Line':
        return Icons.medical_services_outlined;
      case 'Stabling Line':
        return Icons.garage_outlined;
      case 'Main Line':
        return Icons.straight;
      case 'Loop Line':
        return Icons.turn_right;
      case 'Pit Line':
        return Icons.build_circle_outlined;
      case 'Washing Line':
        return Icons.local_car_wash_outlined;
      case 'Level Crossing (LC) Gate Line':
        return Icons.shield_outlined;
      default:
        return Icons.alt_route;
    }
  }

  bool _isLoading = true;
  List<dynamic> _yards = [];
  List<dynamic> _unassignedDeadEnds = [];
  List<dynamic> _allDevices = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    
    final yardsResult = await ApiService.fetchYards();
    final devicesResult = await ApiService.fetchDevices();
    
    if (mounted) {
      if (yardsResult['success']) {
        setState(() {
          _yards = yardsResult['data'];
        });
      }
      
      if (devicesResult['success']) {
        _allDevices = devicesResult['data'] as List<dynamic>;
        _unassignedDeadEnds = _allDevices.where((d) {
          final type = (d['device_type'] ?? d['product_type'] ?? '').toString().toUpperCase();
          final pType = (d['product_type'] ?? '').toString().toUpperCase();
          final code = (d['device_code'] ?? d['device_id'] ?? '').toString().toUpperCase();
          return type.contains('DEAD') || type.contains('TRANSMITTER') || pType.contains('TRANSMITTER') || code.startsWith('TX') || code.startsWith('DE') || code.contains('TRANSMITTER');
        }).toList();
      }

      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: const Text('Yard & Line Setup', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1A2A42), Color(0xFF0F172A)],
            ),
          ),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
        ),
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.5),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _fetchData)
        ],
      ),
      body: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _fetchData, child: _buildYardList()),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMenu,
        backgroundColor: Colors.blueAccent,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Create', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildYardList() {
    if (_yards.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 100),
          Center(child: Text('No yards configured yet.', style: TextStyle(color: AppTheme.subtitleColor)))
        ],
      );
    }
    
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16.0),
      itemCount: _yards.length,
      itemBuilder: (context, index) {
        final yard = _yards[index];
        final List lines = yard['lines'] ?? [];
        final session = UserSession();
        final bool yardHasAssignedDevices = lines.any((l) => l['assigned_de'] != null || l['assigned_device_id'] != null);
        
        return Card(
          margin: const EdgeInsets.only(bottom: 16.0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            backgroundColor: Colors.white,
            collapsedBackgroundColor: Colors.white,
            title: Text(
              yard['yard_name'] ?? 'Unknown Yard',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.primaryColor),
            ),
            subtitle: Text(
              (yard['division'] != null && yard['division'] != 'N/A' && yard['zone'] != null && yard['zone'] != 'N/A')
                  ? "${yard['division']} • ${yard['zone']} • ${lines.length} Lines"
                  : "${yard['station'] ?? yard['location'] ?? 'Rail Yard'} • ${yard['status']} • ${lines.length} Lines",
              style: const TextStyle(color: AppTheme.subtitleColor, fontSize: 13),
            ),
            leading: const CircleAvatar(
              backgroundColor: Color(0xFFF1F5F9),
              child: Icon(Icons.factory, color: AppTheme.primaryColor),
            ),
            children: [
              Container(
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('CONFIGURED LINES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor, letterSpacing: 1.0)),
                        Wrap(
                          spacing: 8.0,
                          children: [
                            if (session.isSuperAdmin && !yardHasAssignedDevices)
                              TextButton.icon(
                                onPressed: () => _showDeleteYardDialog(yard),
                                icon: const Icon(Icons.delete_outline, size: 16),
                                label: const Text('Delete Yard'),
                                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                              ),
                            TextButton.icon(
                              onPressed: () => _showLineForm(yard['id'].toString()),
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('Add Line'),
                              style: TextButton.styleFrom(foregroundColor: Colors.blueAccent),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...lines.map((line) => _buildLineItem(line)),
                    if (lines.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text('No lines configured in this yard.', style: TextStyle(fontStyle: FontStyle.italic, color: AppTheme.subtitleColor)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLineItem(dynamic line) {
    final bool isActive = line['status'] == 'Active';
    final bool hasDevice = line['assigned_de'] != null;
    final session = UserSession();
    final bool hasLcGate = line['has_lc_gate'] == true || (line['lc_gate_number'] != null && line['lc_gate_number'].toString().isNotEmpty);
    final String lcNum = line['lc_gate_number'] ?? 'LC Gate';
    final String lcStatus = line['lc_gate_status'] ?? 'CLOSED_INTERLOCKED';
    final bool isLcInterlocked = lcStatus == 'CLOSED_INTERLOCKED';
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12.0),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.route, size: 18, color: isActive ? AppTheme.primaryColor : Colors.grey),
                  const SizedBox(width: 8),
                  Text(
                    line['line_name'] ?? 'Unknown Line',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isActive ? AppTheme.primaryColor : Colors.grey),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isActive ? Colors.green.shade50 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: isActive ? Colors.green.shade200 : Colors.grey.shade300),
                ),
                child: Text(
                  line['status'] ?? 'Unknown',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isActive ? Colors.green.shade700 : Colors.grey.shade600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Line Type', style: TextStyle(fontSize: 11, color: AppTheme.subtitleColor)),
                    Text(line['line_type'] ?? 'N/A', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Line Code', style: TextStyle(fontSize: 11, color: AppTheme.subtitleColor)),
                    Text(line['line_code'] ?? 'N/A', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ],
          ),
          if (hasLcGate) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isLcInterlocked
                    ? const Color(0xFF10B981).withValues(alpha: 0.1)
                    : const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isLcInterlocked ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isLcInterlocked ? Icons.shield : Icons.warning_amber_rounded,
                    size: 15,
                    color: isLcInterlocked ? const Color(0xFF047857) : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'LC Gate: $lcNum • ${isLcInterlocked ? "CLOSED & INTERLOCKED" : lcStatus}${line["lc_gate_distance"] != null ? " (${line["lc_gate_distance"]}m)" : ""}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isLcInterlocked ? const Color(0xFF047857) : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8.0),
            child: Divider(),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.vertical_align_bottom, size: 16, color: AppTheme.subtitleColor),
                  const SizedBox(width: 4),
                  const Text('Assigned Device: ', style: TextStyle(fontSize: 12, color: AppTheme.subtitleColor)),
                  Text(
                    hasDevice ? line['assigned_de'] : 'None',
                    style: TextStyle(
                      fontSize: 13, 
                      fontWeight: FontWeight.bold, 
                      color: hasDevice ? Colors.blueAccent : Colors.redAccent
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Safe Deletion: Only Super Admin can delete, and only if no device is assigned to the line
                  if (session.isSuperAdmin && !hasDevice) ...[
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                      onPressed: () => _showDeleteLineDialog(line),
                      tooltip: 'Delete Line',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                    const SizedBox(width: 16),
                  ],
                  if (hasDevice)
                    InkWell(
                      onTap: () => _handleUnassign(line),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                        child: Text('UNASSIGN', style: TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _showAssignForm(line),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(hasDevice ? 'REPLACE' : 'ASSIGN', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _handleUnassign(dynamic line) {
    final String assignedCode = line['assigned_de'];
    final String? assignedDeviceId = line['assigned_device_id']?.toString();
    if (assignedDeviceId == null) return;
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Assignment?'),
        content: Text("Are you sure you want to unassign $assignedCode from ${line['line_name']}?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              
              showDialog(
                context: context, barrierDismissible: false,
                builder: (context) => const Center(child: CircularProgressIndicator())
              );
              
              final result = await ApiService.assignDeviceToLine(assignedDeviceId, null);
              
              if (mounted) {
                 Navigator.pop(context); // close loading
                 if (result['success']) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Device Unassigned successfully!')));
                    _fetchData();
                 } else {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
                 }
              }
            },
            child: const Text('UNASSIGN', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showDeleteYardDialog(dynamic yard) {
    String typedName = '';
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return AlertDialog(
            title: const Text('Delete Yard?', style: TextStyle(color: Colors.redAccent)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("This will permanently delete the yard '${yard['yard_name']}' and ALL of its configured lines. This action cannot be undone.", style: const TextStyle(color: AppTheme.subtitleColor)),
                const SizedBox(height: 16),
                Text("Please type '${yard['yard_name']}' to confirm:"),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (val) => setDialogState(() => typedName = val),
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
              TextButton(
                onPressed: (typedName != yard['yard_name'] || isSubmitting) ? null : () async {
                  setDialogState(() => isSubmitting = true);
                  final result = await ApiService.deleteYard(yard['id'].toString());
                  if (mounted) {
                    Navigator.pop(ctx);
                    if (result['success']) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yard deleted successfully!')));
                      _fetchData();
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
                    }
                  }
                },
                child: isSubmitting 
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) 
                  : const Text('DELETE YARD', style: TextStyle(color: Colors.red)),
              ),
            ],
          );
        }
      ),
    );
  }

  void _showDeleteLineDialog(dynamic line) {
    bool isSubmitting = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return AlertDialog(
            title: const Text('Delete Line?', style: TextStyle(color: Colors.redAccent)),
            content: Text("Are you sure you want to delete the line '${line['line_name']}'?"),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
              TextButton(
                onPressed: isSubmitting ? null : () async {
                  setDialogState(() => isSubmitting = true);
                  final result = await ApiService.deleteYardLine(line['yard_id'].toString(), line['id'].toString());
                  if (mounted) {
                    Navigator.pop(ctx);
                    if (result['success']) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Line deleted successfully!')));
                      _fetchData();
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
                    }
                  }
                },
                child: isSubmitting 
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) 
                  : const Text('DELETE', style: TextStyle(color: Colors.red)),
              ),
            ],
          );
        }
      ),
    );
  }

  void _showAddMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24.0),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Create New...', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryColor)),
            const SizedBox(height: 16),
            ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.factory, color: AppTheme.primaryColor)),
              title: const Text('Yard'),
              subtitle: const Text('Add a new train yard to the station'),
              onTap: () {
                Navigator.pop(context);
                _showYardForm();
              },
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _showYardForm() {
    final nameController = TextEditingController();
    final stationController = TextEditingController();
    String? selectedZone;
    String? selectedDivision;
    bool isSubmitting = false;

    // Filter available zones based on session role if restricted
    final session = UserSession();
    List<String> availableZones = _railwayHierarchy.keys.toList();
    if (session.isZoneAdmin && session.assignedZones.isNotEmpty) {
      availableZones = _railwayHierarchy.keys
          .where((z) => session.assignedZones.contains(z))
          .toList();
      if (availableZones.isEmpty) availableZones = session.assignedZones;
    } else if (session.isDivisionAdmin && session.assignedDivisions.isNotEmpty) {
      availableZones = _railwayHierarchy.entries
          .where((e) => e.value.any((div) => session.assignedDivisions.contains(div)))
          .map((e) => e.key)
          .toList();
      if (availableZones.isEmpty) availableZones = _railwayHierarchy.keys.toList();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          final availableDivisions = selectedZone != null 
              ? (_railwayHierarchy[selectedZone] ?? <String>[]) 
              : <String>[];

          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.82,
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24, right: 24, top: 24
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Create Yard', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.primaryColor)),
                          Text('Strict Zone & Division Mapping', style: TextStyle(fontSize: 12, color: AppTheme.subtitleColor)),
                        ],
                      ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      children: [
                        const SizedBox(height: 16),
                        // 1. Zone Selection
                        const Row(
                          children: [
                            Icon(Icons.public, size: 16, color: AppTheme.primaryColor),
                            SizedBox(width: 6),
                            Text('1. Railway Zone *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: AppTheme.backgroundColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: selectedZone,
                              hint: const Text('Select Railway Zone'),
                              items: availableZones.map((z) => DropdownMenuItem(
                                value: z,
                                child: Text(z, overflow: TextOverflow.ellipsis),
                              )).toList(),
                              onChanged: (val) {
                                setModalState(() {
                                  selectedZone = val;
                                  selectedDivision = null; // Reset division when zone changes
                                });
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),
                        // 2. Division Selection (Strictly dependant on selected Zone)
                        const Row(
                          children: [
                            Icon(Icons.account_tree_outlined, size: 16, color: AppTheme.primaryColor),
                            SizedBox(width: 6),
                            Text('2. Railway Division *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: selectedZone == null ? Colors.grey.shade100 : AppTheme.backgroundColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: selectedDivision,
                              hint: Text(selectedZone == null ? 'Select Zone First' : 'Select Division'),
                              items: availableDivisions.map((d) => DropdownMenuItem(
                                value: d,
                                child: Text(d, overflow: TextOverflow.ellipsis),
                              )).toList(),
                              onChanged: selectedZone == null ? null : (val) {
                                setModalState(() {
                                  selectedDivision = val;
                                });
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),
                        // 3. Station
                        const Row(
                          children: [
                            Icon(Icons.train_outlined, size: 16, color: AppTheme.primaryColor),
                            SizedBox(width: 6),
                            Text('3. Station *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: stationController,
                          decoration: InputDecoration(
                            hintText: 'e.g. Khatipura, Jaipur, Ghorpadi',
                            filled: true,
                            fillColor: AppTheme.backgroundColor,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppTheme.borderColor)),
                          ),
                        ),

                        const SizedBox(height: 16),
                        // 4. Yard Name
                        const Row(
                          children: [
                            Icon(Icons.factory_outlined, size: 16, color: AppTheme.primaryColor),
                            SizedBox(width: 6),
                            Text('4. Yard Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: nameController,
                          decoration: InputDecoration(
                            hintText: 'e.g. North Yard, Marshalling Yard, Coaching Yard',
                            filled: true,
                            fillColor: AppTheme.backgroundColor,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppTheme.borderColor)),
                          ),
                        ),

                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isSubmitting ? null : () async {
                              if (selectedZone == null) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Railway Zone')));
                                return;
                              }
                              if (selectedDivision == null) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Railway Division')));
                                return;
                              }
                              if (stationController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Station name is required')));
                                return;
                              }
                              if (nameController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yard name is required')));
                                return;
                              }
                              setModalState(() => isSubmitting = true);
                              final result = await ApiService.createYard(
                                yardName: nameController.text.trim(),
                                zone: selectedZone!,
                                division: selectedDivision!,
                                location: stationController.text.trim(),
                              );
                              if (mounted) {
                                if (result['success']) {
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yard Created Successfully!')));
                                  _fetchData();
                                } else {
                                  setModalState(() => isSubmitting = false);
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blueAccent,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: isSubmitting 
                              ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Text('SAVE YARD', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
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
      ),
    );
  }

  void _showLineForm(String yardId) {
    final nameController = TextEditingController();
    final lcGateNumberController = TextEditingController();
    final lcGateDistanceController = TextEditingController();
    String selectedLineType = 'Pit Line';
    bool hasLcGate = false;
    String lcGateStatus = 'CLOSED_INTERLOCKED';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.82,
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24, right: 24, top: 24
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Add Line', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.primaryColor)),
                          Text('Configure Track Operational Role & LC Gate', style: TextStyle(fontSize: 12, color: AppTheme.subtitleColor)),
                        ],
                      ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      children: [
                        const SizedBox(height: 16),
                        // 1. Line Type Dropdown
                        const Row(
                          children: [
                            Icon(Icons.category_outlined, size: 16, color: AppTheme.primaryColor),
                            SizedBox(width: 6),
                            Text('Line Type *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: AppTheme.backgroundColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: selectedLineType,
                              items: _railwayLineTypes.map((type) => DropdownMenuItem(
                                value: type,
                                child: Row(
                                  children: [
                                    Icon(_getLineTypeIcon(type), size: 16, color: AppTheme.primaryColor),
                                    const SizedBox(width: 10),
                                    Text(type, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              )).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() {
                                    selectedLineType = val;
                                    if (val == 'Level Crossing (LC) Gate Line') {
                                      hasLcGate = true;
                                    }
                                  });
                                }
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),
                        // 2. Line Name
                        const Row(
                          children: [
                            Icon(Icons.route_outlined, size: 16, color: AppTheme.primaryColor),
                            SizedBox(width: 6),
                            Text('Line Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: nameController,
                          decoration: InputDecoration(
                            hintText: 'e.g. Pit Line 1, Stabling Line A, Main Line Up',
                            filled: true,
                            fillColor: AppTheme.backgroundColor,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppTheme.borderColor)),
                          ),
                        ),

                        const SizedBox(height: 20),
                        // 3. Level Crossing (LC) Gate Configuration
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: hasLcGate 
                                ? const Color(0xFF10B981).withValues(alpha: 0.05) 
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: hasLcGate ? const Color(0xFF10B981) : AppTheme.borderColor,
                              width: hasLcGate ? 1.5 : 1.0,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.shield,
                                        size: 18,
                                        color: hasLcGate ? const Color(0xFF047857) : AppTheme.subtitleColor,
                                      ),
                                      const SizedBox(width: 8),
                                      const Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Level Crossing (LC) Gate',
                                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textColor),
                                          ),
                                          Text(
                                            'Interlock safety & proximity protection',
                                            style: TextStyle(fontSize: 10.5, color: AppTheme.subtitleColor),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Switch(
                                    value: hasLcGate,
                                    activeColor: const Color(0xFF10B981),
                                    onChanged: (val) {
                                      setModalState(() {
                                        hasLcGate = val;
                                      });
                                    },
                                  ),
                                ],
                              ),
                              if (hasLcGate) ...[
                                const Divider(height: 20),
                                const Text('LC Gate Number / ID *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: lcGateNumberController,
                                  decoration: InputDecoration(
                                    hintText: 'e.g. LC-14 (Special Class), Gate 22',
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppTheme.borderColor)),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text('Interlocking & Gate Status *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: AppTheme.borderColor),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      value: lcGateStatus,
                                      items: const [
                                        DropdownMenuItem(
                                          value: 'CLOSED_INTERLOCKED',
                                          child: Text('Closed & Interlocked (Safe for Shunting)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
                                        ),
                                        DropdownMenuItem(
                                          value: 'OPEN_CAUTION',
                                          child: Text('Open (Shunting Caution Required)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                                        ),
                                        DropdownMenuItem(
                                          value: 'NON_INTERLOCKED',
                                          child: Text('Non-Interlocked (Manual Manning Required)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                                        ),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          setModalState(() => lcGateStatus = val);
                                        }
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text('Chainage / Distance to Gate (meters)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: lcGateDistanceController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 150 (distance from dead-end in meters)',
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: AppTheme.borderColor)),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isSubmitting ? null : () async {
                              if (nameController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Line name is required')));
                                return;
                              }
                              if (hasLcGate && lcGateNumberController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('LC Gate Number is required when LC Gate is enabled')));
                                return;
                              }
                              setModalState(() => isSubmitting = true);
                              final result = await ApiService.addYardLine(
                                yardId: yardId,
                                lineName: nameController.text.trim(),
                                lineType: selectedLineType,
                                hasLcGate: hasLcGate,
                                lcGateNumber: hasLcGate ? lcGateNumberController.text.trim() : null,
                                lcGateStatus: hasLcGate ? lcGateStatus : 'CLOSED_INTERLOCKED',
                                lcGateDistance: hasLcGate && lcGateDistanceController.text.trim().isNotEmpty
                                    ? double.tryParse(lcGateDistanceController.text.trim())
                                    : null,
                              );
                              if (mounted) {
                                if (result['success']) {
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Line Created Successfully!')));
                                  _fetchData();
                                } else {
                                  setModalState(() => isSubmitting = false);
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blueAccent,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: isSubmitting 
                              ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Text('SAVE LINE', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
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
      ),
    );
  }

  void _showAssignForm(dynamic line) {
    String? selectedDeviceId = line['assigned_device_id']?.toString();
    if (selectedDeviceId == null && line['assigned_de'] != null) {
      final matched = _unassignedDeadEnds.firstWhere(
        (d) => d['device_code'] == line['assigned_de'],
        orElse: () => null,
      );
      if (matched != null) selectedDeviceId = matched['id'].toString();
    }
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: Container(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Assign Dead End Device to ${line['line_name']}", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryColor)),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 16),
                  const Text('Select Dead End Device', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.subtitleColor)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        itemHeight: 70.0,
                        value: selectedDeviceId,
                        hint: const Text('Select a Dead End Device'),
                        items: [
                          const DropdownMenuItem<String>(
                            value: 'unassign',
                            child: Text('None (Unassign)', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                          ),
                          ..._unassignedDeadEnds.map((d) {
                            String lastSeen = 'Never';
                            final lastTs = d['last_reading_timestamp'] ?? d['last_heartbeat'];
                            if (lastTs != null) {
                              try {
                                final dt = DateTime.parse(lastTs.toString()).toLocal();
                                lastSeen = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                              } catch (_) {}
                            }
                            final code = d['device_code'] ?? d['device_id'] ?? 'DE';
                            final type = d['device_type'] ?? 'Dead End Device';
                            final status = d['health_status'] ?? d['network_status'] ?? 'Online';

                            return DropdownMenuItem<String>(
                              value: d['id'].toString(),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.router, size: 18, color: AppTheme.primaryColor),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text('$code ($type)', 
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), 
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.green.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(status, style: const TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.w600)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text("Last seen: $lastSeen", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                ],
                              ),
                            );
                          }),
                        ],
                        onChanged: (val) {
                          setModalState(() => selectedDeviceId = val);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isSubmitting || selectedDeviceId == null ? null : () async {
                        setModalState(() => isSubmitting = true);
                        Map<String, dynamic> result;
                        if (selectedDeviceId == 'unassign') {
                          // Unassign device from line
                          final currentDevId = line['assigned_device_id'] ?? selectedDeviceId;
                          result = await ApiService.assignDeviceToLine(currentDevId.toString(), null);
                        } else {
                          result = await ApiService.assignDeviceToLine(selectedDeviceId!, line['id']);
                        }
                        if (mounted) {
                           if (result['success']) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Assignment Updated!')));
                              _fetchData();
                           } else {
                              setModalState(() => isSubmitting = false);
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['message'])));
                           }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: isSubmitting 
                       ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                       : const Text('SAVE ASSIGNMENT', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      ),
    );
  }
}
