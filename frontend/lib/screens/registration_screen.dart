import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../services/user_session.dart';
import '../utils/railway_data.dart';

class RegistrationScreen extends StatefulWidget {
  final bool isAdminCreatingUser;
  const RegistrationScreen({super.key, this.isAdminCreatingUser = false});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _fullNameController = TextEditingController();
  final _employeeIdController = TextEditingController();
  final _emailController = TextEditingController();
  final _mobileController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  
  // Assignment selections
  String? _selectedZone;
  String? _selectedDivision;
  String? _selectedStation;
  String? _selectedYard;
  
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isFetchingData = false;
  String? _selectedDesignation;

  List<Map<String, dynamic>> _hierarchyZones = [];

  List<String> get _designations {
    final role = UserSession().role;
    if (widget.isAdminCreatingUser) {
      if (role == 'yard_admin') {
        return ['Shunting Supervisor', 'Shunter'];
      } else if (role == 'supervisor') {
        return ['Shunter'];
      } else if (role == 'zone_admin') {
        return [
          'Division Administrator',
          'Yard Administrator',
          'Shunting Supervisor',
          'Shunter',
        ];
      }
    }
    return [
      'Zone Administrator',
      'Division Administrator',
      'Yard Administrator',
      'Shunting Supervisor',
      'Shunter',
    ];
  }

  @override
  void initState() {
    super.initState();
    _fetchAssignmentData();
  }

  Future<void> _fetchAssignmentData() async {
    setState(() => _isFetchingData = true);
    try {
      final res = await ApiService.fetchPublicHierarchy();
      if (!mounted) return;
      if (res['success'] == true) {
        final rawZones = List<Map<String, dynamic>>.from(
          (res['data']['zones'] ?? []).map((z) => Map<String, dynamic>.from(z)),
        );
        if (UserSession().role == 'zone_admin' && UserSession().assignedZones.isNotEmpty) {
          _hierarchyZones = rawZones.where((z) => UserSession().assignedZones.contains(z['zone'])).toList();
        } else {
          _hierarchyZones = rawZones;
        }
      }
    } finally {
      if (mounted) setState(() => _isFetchingData = false);
    }
  }

  List<String> get _zoneNames {
    // Strict yard-first: only show zones that actually have a created yard in _hierarchyZones
    final allZones = _hierarchyZones
        .map((z) => z['zone'].toString())
        .where((name) => name.isNotEmpty)
        .toList();
    if (UserSession().role == 'zone_admin' && UserSession().assignedZones.isNotEmpty) {
      return allZones.where((z) => UserSession().assignedZones.contains(z)).toList();
    }
    return allZones;
  }

  List<Map<String, dynamic>> get _divisionsForSelectedZone {
    if (_selectedZone == null) return [];
    final z = _hierarchyZones.firstWhere(
      (z) => z['zone'] == _selectedZone,
      orElse: () => {},
    );
    return List<Map<String, dynamic>>.from(
      (z['divisions'] ?? []).map((d) => Map<String, dynamic>.from(d)),
    );
  }

  List<String> get _divisionNames {
    // Strict yard-first: only show divisions for this zone that actually have a created yard
    return _divisionsForSelectedZone
        .map((d) => d['division'].toString())
        .where((name) => name.isNotEmpty)
        .toList();
  }

  List<Map<String, dynamic>> get _stationsForSelectedDivision {
    if (_selectedDivision == null) return [];
    final d = _divisionsForSelectedZone.firstWhere(
      (d) => d['division'] == _selectedDivision,
      orElse: () => {},
    );
    return List<Map<String, dynamic>>.from(
      (d['stations'] ?? []).map((s) => Map<String, dynamic>.from(s)),
    );
  }

  List<String> get _stationNames =>
      _stationsForSelectedDivision.map((s) => s['station'].toString()).toList();

  List<Map<String, dynamic>> get _yardsForSelectedStation {
    if (_selectedStation == null) return [];
    final s = _stationsForSelectedDivision.firstWhere(
      (s) => s['station'] == _selectedStation,
      orElse: () => {},
    );
    final allYards = List<Map<String, dynamic>>.from(
      (s['yards'] ?? []).map((y) => Map<String, dynamic>.from(y)),
    );
    if (UserSession().isShuntingSupervisor && UserSession().assignedYards.isNotEmpty) {
      final myYardIds = UserSession().assignedYards.map((y) => y['id'].toString()).toSet();
      return allYards.where((y) => myYardIds.contains(y['id'].toString())).toList();
    }
    return allYards;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _employeeIdController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    final fullName = _fullNameController.text.trim();
    final employeeId = _employeeIdController.text.trim();
    final email = _emailController.text.trim();
    final mobileNumber = _mobileController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (fullName.isEmpty || employeeId.isEmpty || email.isEmpty || mobileNumber.isEmpty || password.isEmpty || _selectedDesignation == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill in all required fields')));
      return;
    }

    if (mobileNumber.replaceAll(RegExp(r'\D'), '').length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a valid 10-digit mobile number')));
      return;
    }

    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Passwords do not match')));
      return;
    }

    List<String>? assignedZones;
    List<String>? assignedDivisions;
    List<String>? assignedYards;
    String? parentZone;

    if (_selectedDesignation == 'Zone Administrator') {
      if (_selectedZone == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Zone')));
        return;
      }
      assignedZones = [_selectedZone!];
    } else if (_selectedDesignation == 'Division Administrator') {
      if (_selectedZone == null || _selectedDivision == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select Zone and Division')));
        return;
      }
      assignedDivisions = [_selectedDivision!];
      parentZone = _selectedZone;
    } else if (['Yard Administrator', 'Shunting Supervisor', 'Shunter'].contains(_selectedDesignation)) {
      if (_selectedYard == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Yard. If none exist, ask your Zone/Division Admin to create one first.')));
        return;
      }
      assignedYards = [_selectedYard!];
    }

    setState(() { _isLoading = true; });

    try {
      final result = await ApiService.registerUser(
        fullName: fullName,
        employeeId: employeeId,
        email: email,
        mobileNumber: mobileNumber,
        designation: _selectedDesignation!,
        password: password,
        isAdminCreatingUser: widget.isAdminCreatingUser,
        assignedZones: assignedZones,
        assignedDivisions: assignedDivisions,
        assignedYards: assignedYards,
        parentZone: parentZone,
      );

      if (!mounted) return;

      if (result['success']) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result['data']['message'] ?? 'Registration Successful!'), backgroundColor: Colors.green),
        );
        Navigator.pop(context); // Go back
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result['message']), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Registration failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() { _isLoading = false; });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.primaryColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Create Account'),
      ),
      body: _isFetchingData
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icon and Title Row
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.manage_accounts_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Text(
                          'Join the Safety Network',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.primaryColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Complete your profile to access rail shunting operations and safety logs.',
                    style: TextStyle(color: AppTheme.subtitleColor, fontSize: 14),
                  ),
                  const SizedBox(height: 32),
                  
                  // Form Fields
                  _buildLabel('Full Name'),
                  TextField(controller: _fullNameController, decoration: const InputDecoration(hintText: 'John Doe')),
                  const SizedBox(height: 16),
                  
                  _buildLabel('Employee ID'),
                  TextField(controller: _employeeIdController, decoration: const InputDecoration(hintText: 'RS-10294')),
                  const SizedBox(height: 16),
                  
                  _buildLabel('Email Address'),
                  TextField(controller: _emailController, decoration: const InputDecoration(hintText: 'name@railway.gov')),
                  const SizedBox(height: 16),

                  _buildLabel('Mobile Number'),
                  TextField(
                    controller: _mobileController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(hintText: '9876543210'),
                  ),
                  const SizedBox(height: 16),
                  
                  _buildLabel('Designation'),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(hintText: 'Select position'),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    value: _selectedDesignation,
                    items: _designations.map((String value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
                    onChanged: (newValue) => setState(() {
                      _selectedDesignation = newValue;
                      _selectedZone = null;
                      _selectedDivision = null;
                      _selectedStation = null;
                      _selectedYard = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  
                  // Dynamic Cascading Location Fields: Zone -> Division -> Station -> Yard
                  if (_selectedDesignation != null) ...[
                    _buildLabel('Zone'),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(hintText: 'Select Zone'),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      value: _zoneNames.contains(_selectedZone) ? _selectedZone : null,
                      items: _zoneNames.map((z) => DropdownMenuItem(value: z, child: Text(z))).toList(),
                      onChanged: (val) => setState(() {
                        _selectedZone = val;
                        _selectedDivision = null;
                        _selectedStation = null;
                        _selectedYard = null;
                      }),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (_selectedDesignation == 'Division Administrator' ||
                      ['Yard Administrator', 'Shunting Supervisor', 'Shunter'].contains(_selectedDesignation)) ...[
                    _buildLabel('Division'),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(hintText: 'Select Division'),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      value: _divisionNames.contains(_selectedDivision) ? _selectedDivision : null,
                      items: _divisionNames.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                      onChanged: _selectedZone == null
                          ? null
                          : (val) => setState(() {
                                _selectedDivision = val;
                                _selectedStation = null;
                                _selectedYard = null;
                              }),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (['Yard Administrator', 'Shunting Supervisor', 'Shunter'].contains(_selectedDesignation)) ...[
                    if (_selectedDivision != null && _stationsForSelectedDivision.isEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline, color: Colors.orange, size: 18),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'No yards created in this division yet. Please ask your Zone or Division Administrator to create a yard first.',
                                style: TextStyle(fontSize: 12, color: Colors.orange),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    _buildLabel('Station'),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(hintText: 'Select Station'),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      value: _stationNames.contains(_selectedStation) ? _selectedStation : null,
                      items: _stationNames.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                      onChanged: _selectedDivision == null
                          ? null
                          : (val) => setState(() {
                                _selectedStation = val;
                                _selectedYard = null;
                              }),
                    ),
                    const SizedBox(height: 16),

                    _buildLabel('Assigned Yard'),
                    DropdownButtonFormField<String>(
                      decoration: InputDecoration(
                        hintText: _selectedStation == null
                            ? 'Select Station first'
                            : (_yardsForSelectedStation.isEmpty ? 'No yards created under this station' : 'Select Yard'),
                      ),
                      icon: const Icon(Icons.keyboard_arrow_down),
                      value: _yardsForSelectedStation.any((y) => y['id'].toString() == _selectedYard) ? _selectedYard : null,
                      items: _yardsForSelectedStation
                          .map((y) => DropdownMenuItem<String>(
                                value: y['id'].toString(),
                                child: Text('${y['yard_name']} (${y['yard_code']})'),
                              ))
                          .toList(),
                      onChanged: (_selectedStation == null || _yardsForSelectedStation.isEmpty)
                          ? null
                          : (val) => setState(() => _selectedYard = val),
                    ),
                    const SizedBox(height: 16),
                  ],
                  
                  _buildLabel('Password'),
                  TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      hintText: '••••••••',
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  _buildLabel('Confirm Password'),
                  TextField(
                    controller: _confirmPasswordController,
                    obscureText: true,
                    decoration: const InputDecoration(hintText: '••••••••'),
                  ),
                  const SizedBox(height: 24),
                  
                  ElevatedButton(
                    onPressed: _isLoading ? null : _handleRegister,
                    child: _isLoading
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Register'),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildLabel(String text) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.subtitleColor)),
        const SizedBox(height: 8),
      ],
    );
  }
}
