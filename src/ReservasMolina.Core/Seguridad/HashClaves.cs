using System.Security.Cryptography;

namespace ReservasMolina.Core.Seguridad;

/// <summary>
/// Hash de contraseñas con PBKDF2-SHA512 (100 000 iteraciones y sal aleatoria de 16 bytes).
/// Formato guardado: PBKDF2-SHA512$iteraciones$sal(Base64)$hash(Base64).
/// La comparación se hace en tiempo constante para no filtrar información.
/// </summary>
public static class HashClaves
{
    private const string Prefijo = "PBKDF2-SHA512";
    private const int Iteraciones = 100_000;
    private const int TamanoSal = 16;
    private const int TamanoHash = 32;

    public static string Crear(string clave)
    {
        ArgumentException.ThrowIfNullOrEmpty(clave);

        var sal = RandomNumberGenerator.GetBytes(TamanoSal);
        var hash = Rfc2898DeriveBytes.Pbkdf2(clave, sal, Iteraciones, HashAlgorithmName.SHA512, TamanoHash);

        return $"{Prefijo}${Iteraciones}${Convert.ToBase64String(sal)}${Convert.ToBase64String(hash)}";
    }

    public static bool Verificar(string clave, string hashGuardado)
    {
        if (string.IsNullOrEmpty(clave) || string.IsNullOrEmpty(hashGuardado)) return false;

        var partes = hashGuardado.Split('$');
        if (partes.Length != 4 || partes[0] != Prefijo) return false;
        if (!int.TryParse(partes[1], out var iteraciones) || iteraciones < 10_000) return false;

        byte[] sal, esperado;
        try
        {
            sal = Convert.FromBase64String(partes[2]);
            esperado = Convert.FromBase64String(partes[3]);
        }
        catch (FormatException)
        {
            return false;
        }

        var calculado = Rfc2898DeriveBytes.Pbkdf2(clave, sal, iteraciones, HashAlgorithmName.SHA512, esperado.Length);
        return CryptographicOperations.FixedTimeEquals(calculado, esperado);
    }

    /// <summary>Hash válido de una clave aleatoria; sirve para igualar tiempos cuando el usuario no existe.</summary>
    public static readonly string HashFicticio = Crear(Guid.NewGuid().ToString("N"));
}
