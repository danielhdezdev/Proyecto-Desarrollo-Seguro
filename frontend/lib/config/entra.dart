/// Identificadores públicos del laboratorio. No hay client secret ni conexión SQL.
class EntraConfig {
  static const tenantId = '2b50cacc-7274-4976-b71f-5df60e0fdfe3';
  static const webClientId = '75f0131f-4e76-4bd7-bcd6-18d0e0f65473';
  static const apiScope =
      'api://46ba60f3-2a24-44b9-84ec-9b0fc37610a1/access_as_user';

  static final authority = Uri.parse(
    'https://login.microsoftonline.com/$tenantId/v2.0',
  );

  /// Tiene que coincidir con el redirect SPA registrado en Entra.
  static final redirectUri = Uri.parse('http://localhost:3000/');

  static final apiBaseUri = Uri.parse('http://localhost:8000');
}
