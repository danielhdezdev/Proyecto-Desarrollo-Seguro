class CurrentUser {
  const CurrentUser({
    required this.objectId,
    required this.tenantId,
    required this.roles,
  });

  final String objectId;
  final String tenantId;
  final List<String> roles;

  bool hasRole(String role) => roles.contains(role);

  String get roleLabel {
    const names = {
      'recepcion': 'Recepción',
      'medico': 'Médico',
      'admin_app': 'Administración',
      'auditor': 'Auditoría',
    };
    if (roles.isEmpty) return 'Sin rol';
    return roles.map((role) => names[role] ?? role).join(', ');
  }

  factory CurrentUser.fromJson(Map<String, dynamic> json) {
    final roles = json['roles'];
    return CurrentUser(
      objectId: json['object_id'] as String,
      tenantId: json['tenant_id'] as String,
      roles: roles is List ? roles.whereType<String>().toList() : const [],
    );
  }
}

class RoleSection {
  const RoleSection({
    required this.role,
    required this.title,
    required this.detail,
  });

  final String role;
  final String title;
  final String detail;
}

const roleSections = <RoleSection>[
  RoleSection(
    role: 'recepcion',
    title: 'Pacientes',
    detail: 'Alta, consulta y datos de contacto.',
  ),
  RoleSection(
    role: 'recepcion',
    title: 'Citas',
    detail: 'Agenda, reserva y cancelación.',
  ),
  RoleSection(
    role: 'medico',
    title: 'Expedientes asignados',
    detail: 'Pacientes y notas de tus asignaciones.',
  ),
  RoleSection(
    role: 'medico',
    title: 'Agenda',
    detail: 'Citas propias. Una cita no abre el expediente.',
  ),
  RoleSection(
    role: 'admin_app',
    title: 'Asignaciones',
    detail: 'Relación entre médico y paciente.',
  ),
  RoleSection(
    role: 'admin_app',
    title: 'Usuarios',
    detail: 'Estado local de las cuentas. Sin notas clínicas.',
  ),
  RoleSection(
    role: 'auditor',
    title: 'Auditoría',
    detail: 'Metadatos de acceso. Sin contenido de notas.',
  ),
];
