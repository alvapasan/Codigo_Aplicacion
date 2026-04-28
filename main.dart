import 'package:flutter/material.dart';
import 'package:postgres/postgres.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMC FMS Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF0284c7),
        scaffoldBackgroundColor: const Color(0xFF1e293b),
      ),
      home: const LoginPage(),
    );
  }
}

// --- PÁGINA DE LOGIN ---
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  String? selectedUser;
  List<String> users = [];
  final TextEditingController _passController = TextEditingController();

  final endpoint = Endpoint(
    host: 'hdb-4bxfwXyP.db.rocketadmin.com',
    database: 'hdb_4bxfwXyP',
    username: 'hdb_4bxfwXyP',
    password: 'SnFBpxwYXZRzQKA9XuU_L8Buny2GbH17',
  );

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    try {
      final conn = await Connection.open(endpoint, settings: const ConnectionSettings(sslMode: SslMode.disable));
      final results = await conn.execute('SELECT nombre_completo FROM usuarios_login');
      setState(() {
        users = results.map((row) => row[0].toString().trim()).toList();
      });
      await conn.close();
    } catch (e) {
      print("Error: $e");
    }
  }

  void _showPasswordDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1e293b),
        title: const Text("🔐 IDENTIFICACIÓN"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Hola $selectedUser, introduce tu clave:", style: const TextStyle(fontSize: 12, color: Colors.white70)),
            TextField(
              controller: _passController, 
              obscureText: true, 
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCELAR")),
          ElevatedButton(onPressed: _validateLogin, child: const Text("ENTRAR")),
        ],
      ),
    );
  }

  Future<void> _validateLogin() async {
    final conn = await Connection.open(endpoint, settings: const ConnectionSettings(sslMode: SslMode.disable));
    final result = await conn.execute(
      'SELECT usuario FROM usuarios_login WHERE nombre_completo = \$1 AND password = \$2',
      parameters: [selectedUser, _passController.text],
    );
    await conn.close();

    if (result.isNotEmpty) {
      Navigator.pop(context); 
      Navigator.push(context, MaterialPageRoute(builder: (context) => const HistorialPage()));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Clave incorrecta ❌")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Container(
          padding: const EdgeInsets.all(25),
          margin: const EdgeInsets.all(30),
          decoration: BoxDecoration(
            color: const Color(0xFF334155), // Un gris azulado más oscuro para que resalte el blanco
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: const Color(0xFF0284c7), width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.factory, size: 50, color: Color(0xFF38bdf8)),
              const SizedBox(height: 10),
              const Text("ACCESO SISTEMA SMC", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 25),
              DropdownButton<String>(
                isExpanded: true,
                value: selectedUser,
                hint: const Text("Selecciona tu nombre", style: TextStyle(color: Colors.white70)),
                dropdownColor: const Color(0xFF1e293b),
                iconEnabledColor: Colors.white,
                underline: Container(height: 2, color: const Color(0xFF0284c7)),
                items: users.map((u) => DropdownMenuItem(
                  value: u, 
                  child: Text(u, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500))
                )).toList(),
                onChanged: (val) {
                  setState(() => selectedUser = val);
                  _showPasswordDialog();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- PÁGINA DE HISTORIAL ---
class HistorialPage extends StatefulWidget {
  const HistorialPage({super.key});

  @override
  State<HistorialPage> createState() => _HistorialPageState();
}

class _HistorialPageState extends State<HistorialPage> {
  DateTime selectedDate = DateTime.now();
  String filterUser = "Producción total";
  List<String> availableUsers = ["Producción total"];
  List<Map<String, dynamic>> tableData = [];

  final endpoint = Endpoint(
    host: 'hdb-4bxfwXyP.db.rocketadmin.com',
    database: 'hdb_4bxfwXyP',
    username: 'hdb_4bxfwXyP',
    password: 'SnFBpxwYXZRzQKA9XuU_L8Buny2GbH17',
  );

  @override
  void initState() {
    super.initState();
    _fetchAvailableUsers();
    _fetchHistory();
  }

  Future<void> _fetchAvailableUsers() async {
    final conn = await Connection.open(endpoint, settings: const ConnectionSettings(sslMode: SslMode.disable));
    // Obtenemos los códigos de usuario (RGR, FHC, AAS...)
    final results = await conn.execute('SELECT DISTINCT usuario FROM registro_piezas WHERE usuario IS NOT NULL');
    setState(() {
      for (var row in results) {
        String userCode = row[0].toString().trim();
        if (userCode.isNotEmpty && !availableUsers.contains(userCode)) {
          availableUsers.add(userCode);
        }
      }
    });
    await conn.close();
  }

  Future<void> _fetchHistory() async {
    final conn = await Connection.open(endpoint, settings: const ConnectionSettings(sslMode: SslMode.disable));
    String dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);
    
    final results = await conn.execute(
      'SELECT tipo_pieza, SUM(cantidad) FROM registro_piezas WHERE fecha = \$1 AND (\$2 = \'Producción total\' OR usuario = \$2) GROUP BY tipo_pieza',
      parameters: [dateStr, filterUser],
    );

    setState(() {
      tableData = results.map((row) => {
        'tipo': row[0]?.toString() ?? 'Desconocido',
        'cantidad': int.tryParse(row[1]?.toString() ?? '0') ?? 0,
      }).toList();
    });
    await conn.close();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("PANEL DE CONTROL"),
        automaticallyImplyLeading: false, // QUITA LA FLECHA DE SALIR
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.red, size: 28), 
            onPressed: () => Navigator.pop(context)
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              color: const Color(0xFF0f172a),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_search, color: Colors.blueAccent),
                      const SizedBox(width: 15),
                      Expanded(
                        child: DropdownButton<String>(
                          value: filterUser,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF1e293b),
                          items: availableUsers.map((u) => DropdownMenuItem(
                            value: u, 
                            child: Text(u, style: const TextStyle(color: Colors.white))
                          )).toList(),
                          onChanged: (val) {
                            setState(() => filterUser = val!);
                            _fetchHistory();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context, 
                        initialDate: selectedDate, 
                        firstDate: DateTime(2024), 
                        lastDate: DateTime.now()
                      );
                      if (picked != null) {
                        setState(() => selectedDate = picked);
                        _fetchHistory();
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.event, color: Colors.blueAccent),
                          const SizedBox(width: 15),
                          Text("Día: ${DateFormat('dd/MM/yyyy').format(selectedDate)}", style: const TextStyle(fontSize: 16)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (tableData.isNotEmpty)
              SizedBox(
                height: 220,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 45,
                    sections: tableData.map((d) => PieChartSectionData(
                      value: d['cantidad'].toDouble(),
                      title: '${d['cantidad']}',
                      color: Colors.primaries[tableData.indexOf(d) % Colors.primaries.length],
                      radius: 55,
                      titleStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                    )).toList(),
                  ),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Text("Sin datos para esta selección", style: TextStyle(color: Colors.white54)),
              ),
            const SizedBox(height: 10),
            DataTable(
              columnSpacing: 30,
              headingRowColor: MaterialStateProperty.all(const Color(0xFF334155)),
              columns: const [
                DataColumn(label: Text('TIPO PIEZA', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueAccent))),
                DataColumn(label: Text('CANTIDAD', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueAccent))),
              ],
              rows: tableData.map((d) => DataRow(cells: [
                DataCell(Text(d['tipo'])),
                DataCell(Center(child: Text(d['cantidad'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)))),
              ])).toList(),
            ),
          ],
        ),
      ),
    );
  }
}