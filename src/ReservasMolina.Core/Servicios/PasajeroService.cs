using System.Text.RegularExpressions;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>CRUD de pasajeros de demostración (perfil Boletería). La baja es lógica.</summary>
public sealed partial class PasajeroService
{
    private readonly IPasajerosRepositorio _pasajeros;

    public PasajeroService(IPasajerosRepositorio pasajeros) => _pasajeros = pasajeros;

    public Task<IReadOnlyList<PasajeroOpcion>> ListarOpcionesAsync(CancellationToken ct = default) =>
        _pasajeros.ListarOpcionesAsync(ct);

    public Task<IReadOnlyList<Pasajero>> ListarAsync(string? codigo, CancellationToken ct = default) =>
        _pasajeros.ListarAsync(string.IsNullOrWhiteSpace(codigo) ? null : codigo.Trim(), ct);

    public Task<Pasajero?> ObtenerAsync(int pasajeroId, CancellationToken ct = default) =>
        _pasajeros.ObtenerAsync(pasajeroId, ct);

    public Task<int> CrearAsync(string codigo, string nombre, CancellationToken ct = default)
    {
        var (c, n) = Normalizar(codigo, nombre);
        return _pasajeros.CrearAsync(c, n, ct);
    }

    public Task EditarAsync(int pasajeroId, string codigo, string nombre, CancellationToken ct = default)
    {
        if (pasajeroId <= 0) throw new ValidacionException("Pasajero no válido.");
        var (c, n) = Normalizar(codigo, nombre);
        return _pasajeros.EditarAsync(pasajeroId, c, n, ct);
    }

    public Task DesactivarAsync(int pasajeroId, CancellationToken ct = default)
    {
        if (pasajeroId <= 0) throw new ValidacionException("Pasajero no válido.");
        return _pasajeros.DesactivarAsync(pasajeroId, ct);
    }

    public static (string Codigo, string Nombre) Normalizar(string? codigo, string? nombre)
    {
        // Se aceptan variantes como "p - 123", "P 123" o "P123": se quitan los espacios
        // y, si falta, se agrega el guion, para guardar siempre "P-123".
        var c = Espacios().Replace(codigo ?? string.Empty, string.Empty).ToUpperInvariant();
        if (SinGuion().IsMatch(c))
            c = "P-" + c[1..];
        var n = (nombre ?? string.Empty).Trim();

        if (!FormatoCodigo().IsMatch(c))
            throw new ValidacionException("El código debe ser la letra P, un guion y números, por ejemplo P-123.");
        if (n.Length is < 3 or > 100)
            throw new ValidacionException("El nombre debe tener entre 3 y 100 caracteres.");

        return (c, n);
    }

    [GeneratedRegex(@"^P-\d{1,18}$")]
    private static partial Regex FormatoCodigo();

    [GeneratedRegex(@"\s+")]
    private static partial Regex Espacios();

    [GeneratedRegex(@"^P\d{1,18}$")]
    private static partial Regex SinGuion();
}
