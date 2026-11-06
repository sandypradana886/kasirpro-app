/// Kesalahan aturan bisnis yang pesannya aman ditampilkan ke pengguna.
class BusinessException implements Exception {
  const BusinessException(this.message);
  final String message;

  @override
  String toString() => message;
}

String friendlyError(Object error) {
  if (error is BusinessException) return error.message;
  return 'Terjadi kesalahan. Coba lagi, dan bila masih gagal, mulai ulang aplikasi.';
}
