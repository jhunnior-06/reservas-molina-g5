using System.Text.RegularExpressions;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>Registro de pasajeros (perfil Boletería). La baja es lógica.</summary>
public sealed partial class PasajeroService
{
    private readonly IPasajerosRepositorio _pasajeros;

    public PasajeroService(IPasajerosRepositorio pasajeros) => _pasajeros = pasajeros;

    public Task<IReadOnlyList<PasajeroOpcion>> ListarOpcionesAsync(CancellationToken ct = default) =>
        _pasajeros.ListarOpcionesAsync(ct);

    /// <summary>Lista los pasajeros. <paramref name="buscar"/> puede ser el código (P-20) o el número de documento.</summary>
    public Task<IReadOnlyList<Pasajero>> ListarAsync(string? buscar, CancellationToken ct = default) =>
        _pasajeros.ListarAsync(NormalizarBusqueda(buscar), ct);

    public Task<IReadOnlyList<AsientoPasajero>> ListarAsientosAsync(CancellationToken ct = default) =>
        _pasajeros.ListarAsientosAsync(ct);

    public Task<Pasajero?> ObtenerAsync(int pasajeroId, CancellationToken ct = default) =>
        _pasajeros.ObtenerAsync(pasajeroId, ct);

    public Task<int> CrearAsync(DatosPasajero datos, CancellationToken ct = default) =>
        _pasajeros.CrearAsync(Normalizar(datos), ct);

    public Task EditarAsync(int pasajeroId, DatosPasajero datos, CancellationToken ct = default)
    {
        if (pasajeroId <= 0) throw new ValidacionException("Pasajero no válido.");
        return _pasajeros.EditarAsync(pasajeroId, Normalizar(datos), ct);
    }

    /// <summary>
    /// Devuelve el pasajero con ese documento; si no existe, lo registra. Así la boletería no
    /// duplica a una persona que ya viajó antes.
    /// </summary>
    public async Task<int> ObtenerOCrearAsync(DatosPasajero datos, CancellationToken ct = default)
    {
        var d = Normalizar(datos);
        var existente = (await _pasajeros.ListarAsync(d.NumeroDocumento, ct))
            .FirstOrDefault(p => p.TipoDocumento == d.TipoDocumento && p.NumeroDocumento == d.NumeroDocumento);
        if (existente is not null)
        {
            if (!existente.Activo)
                throw new ValidacionException($"El pasajero con {d.TipoDocumento} {d.NumeroDocumento} está dado de baja.");
            return existente.PasajeroId;
        }
        return await _pasajeros.CrearAsync(d, ct);
    }

    public Task DesactivarAsync(int pasajeroId, CancellationToken ct = default)
    {
        if (pasajeroId <= 0) throw new ValidacionException("Pasajero no válido.");
        return _pasajeros.DesactivarAsync(pasajeroId, ct);
    }

    /// <summary>Limpia y valida los datos antes de enviarlos a la base.</summary>
    public static DatosPasajero Normalizar(DatosPasajero d)
    {
        ArgumentNullException.ThrowIfNull(d);

        var codigo = string.IsNullOrWhiteSpace(d.Codigo) ? null : NormalizarCodigo(d.Codigo);
        var apellidos = NormalizarNombre(d.Apellidos, "Los apellidos");
        var nombres = NormalizarNombre(d.Nombres, "Los nombres");

        var tipo = (d.TipoDocumento ?? string.Empty).Trim().ToUpperInvariant();
        if (!TiposDocumento.Nombres.ContainsKey(tipo))
            throw new ValidacionException("Elija el tipo de documento: DNI, carné de extranjería o pasaporte.");

        var numero = Espacios().Replace(d.NumeroDocumento ?? string.Empty, string.Empty).ToUpperInvariant();
        var numeroValido = tipo switch
        {
            TiposDocumento.Dni => Dni().IsMatch(numero),
            TiposDocumento.CarneExtranjeria => Alfanumerico().IsMatch(numero) && numero.Length is >= 9 and <= 12,
            _ => Alfanumerico().IsMatch(numero) && numero.Length is >= 6 and <= 12
        };
        if (!numeroValido)
            throw new ValidacionException(tipo switch
            {
                TiposDocumento.Dni => "El DNI debe tener 8 dígitos.",
                TiposDocumento.CarneExtranjeria => "El carné de extranjería debe tener entre 9 y 12 letras o números.",
                _ => "El pasaporte debe tener entre 6 y 12 letras o números."
            });

        string? telefono = null;
        if (!string.IsNullOrWhiteSpace(d.Telefono))
        {
            telefono = SeparadoresTelefono().Replace(d.Telefono, string.Empty);
            if (!Telefono().IsMatch(telefono))
                throw new ValidacionException("El teléfono debe tener entre 7 y 15 dígitos (por ejemplo, 987654321).");
        }

        if (d.FechaNacimiento == default)
            throw new ValidacionException("Ingrese la fecha de nacimiento.");
        var hoy = DateOnly.FromDateTime(HoraLima.DesdeUtc(DateTime.UtcNow));
        if (d.FechaNacimiento > hoy || Pasajero.CalcularEdad(d.FechaNacimiento, hoy) > 120)
            throw new ValidacionException("La fecha de nacimiento no es válida.");

        return new DatosPasajero(codigo, apellidos, nombres, tipo, numero, telefono, d.FechaNacimiento);
    }

    /// <summary>Acepta "p - 123", "P 123" o "P123" y devuelve "P-123".</summary>
    public static string NormalizarCodigo(string? codigo)
    {
        var c = Espacios().Replace(codigo ?? string.Empty, string.Empty).ToUpperInvariant();
        if (SinGuion().IsMatch(c))
            c = "P-" + c[1..];
        if (!FormatoCodigo().IsMatch(c))
            throw new ValidacionException("El código debe ser la letra P, un guion y números, por ejemplo P-123.");
        return c;
    }

    private static string? NormalizarBusqueda(string? buscar)
    {
        if (string.IsNullOrWhiteSpace(buscar)) return null;
        var b = Espacios().Replace(buscar, string.Empty).ToUpperInvariant();
        return SinGuion().IsMatch(b) ? "P-" + b[1..] : b;
    }

    private static string NormalizarNombre(string? valor, string campo)
    {
        var v = Espacios().Replace((valor ?? string.Empty).Trim(), " ");
        if (v.Length is < 2 or > 100)
            throw new ValidacionException($"{campo} deben tener entre 2 y 100 caracteres.");
        if (!Nombre().IsMatch(v))
            throw new ValidacionException($"{campo} solo pueden tener letras, espacios, apóstrofo o guion.");
        return v;
    }

    [GeneratedRegex(@"^P-\d{1,18}$")]
    private static partial Regex FormatoCodigo();

    [GeneratedRegex(@"\s+")]
    private static partial Regex Espacios();

    [GeneratedRegex(@"^P\d{1,18}$")]
    private static partial Regex SinGuion();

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
