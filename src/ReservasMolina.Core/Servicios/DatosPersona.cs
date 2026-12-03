using System.Text.RegularExpressions;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// Reglas comunes para los datos de una persona: las usan el pasajero que registra Boletería
/// y el cliente web en "Crear cuenta" y "Mis datos", para que ambos formularios pidan lo mismo.
/// </summary>
public static partial class DatosPersona
{
    /// <summary>Apellidos o nombres: letras, espacios, apóstrofo, punto o guion (2 a 100 caracteres).</summary>
    public static string NormalizarNombre(string? valor, string campo)
    {
        var v = Espacios().Replace((valor ?? string.Empty).Trim(), " ");
        if (v.Length is < 2 or > 100)
            throw new ValidacionException($"{campo} deben tener entre 2 y 100 caracteres.");
        if (!Nombre().IsMatch(v))
            throw new ValidacionException($"{campo} solo pueden tener letras, espacios, apóstrofo o guion.");
        return v;
    }

    /// <summary>DNI de 8 dígitos, carné de extranjería de 9 a 12 o pasaporte de 6 a 12 letras o números.</summary>
    public static (string Tipo, string Numero) NormalizarDocumento(string? tipo, string? numero)
    {
        var t = (tipo ?? string.Empty).Trim().ToUpperInvariant();
        if (!TiposDocumento.Nombres.ContainsKey(t))
            throw new ValidacionException("Elija el tipo de documento: DNI, carné de extranjería o pasaporte.");

        var n = Espacios().Replace(numero ?? string.Empty, string.Empty).ToUpperInvariant();
        var valido = t switch
        {
            TiposDocumento.Dni => Dni().IsMatch(n),
            TiposDocumento.CarneExtranjeria => Alfanumerico().IsMatch(n) && n.Length is >= 9 and <= 12,
            _ => Alfanumerico().IsMatch(n) && n.Length is >= 6 and <= 12
        };
        if (!valido)
            throw new ValidacionException(t switch
            {
                TiposDocumento.Dni => "El DNI debe tener 8 dígitos.",
                TiposDocumento.CarneExtranjeria => "El carné de extranjería debe tener entre 9 y 12 letras o números.",
                _ => "El pasaporte debe tener entre 6 y 12 letras o números."
            });
        return (t, n);
    }

    /// <summary>Teléfono opcional: se quitan espacios, guiones y paréntesis; 7 a 15 dígitos.</summary>
    public static string? NormalizarTelefono(string? telefono)
    {
        if (string.IsNullOrWhiteSpace(telefono)) return null;
        var t = SeparadoresTelefono().Replace(telefono, string.Empty);
        if (!Telefono().IsMatch(t))
            throw new ValidacionException("El teléfono debe tener entre 7 y 15 dígitos (por ejemplo, 987654321).");
        return t;
    }

    /// <summary>Edad declarada, de 0 a 120 años.</summary>
    public static int ValidarEdad(int? edad)
    {
        if (edad is null)
            throw new ValidacionException("Ingrese la edad.");
        if (edad is < 0 or > 120)
            throw new ValidacionException("La edad debe estar entre 0 y 120 años.");
        return edad.Value;
    }

    [GeneratedRegex(@"\s+")]
    internal static partial Regex Espacios();

    [GeneratedRegex(@"^\d{8}$")]
    private static partial Regex Dni();

    [GeneratedRegex(@"^[A-Z0-9]+$")]
    private static partial Regex Alfanumerico();

    [GeneratedRegex(@"[\s\-()]")]
    private static partial Regex SeparadoresTelefono();

    [GeneratedRegex(@"^\+?\d{7,15}$")]
    private static partial Regex Telefono();

    [GeneratedRegex(@"^\p{L}[\p{L} '\-.]*$")]
    private static partial Regex Nombre();
}
