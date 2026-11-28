using System.Net.Mail;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// "Mis datos" del cliente web: lectura y edición de su propia cuenta.
/// Valida con mensajes claros; la base vuelve a validar y solo cambia la cuenta de la sesión.
/// </summary>
public sealed class ClienteService
{
    public static readonly string[] TiposDocumento = ["DNI", "CE", "PASAPORTE"];

    private readonly IClienteRepositorio _repositorio;
    private readonly TimeProvider _reloj;

    public ClienteService(IClienteRepositorio repositorio, TimeProvider reloj)
    {
        _repositorio = repositorio;
        _reloj = reloj;
    }

    public Task<DatosCliente?> ObtenerAsync(CancellationToken ct = default) => _repositorio.ObtenerMisDatosAsync(ct);

    public async Task ActualizarAsync(DatosCliente datos, CancellationToken ct = default)
    {
        var limpio = Normalizar(datos);
        Validar(limpio, DateOnly.FromDateTime(_reloj.GetUtcNow().UtcDateTime));
        await _repositorio.ActualizarMisDatosAsync(limpio, ct);
    }

    public static DatosCliente Normalizar(DatosCliente d)
    {
        static string? Vacio(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();

        return d with
        {
            NombreCompleto = (d.NombreCompleto ?? string.Empty).Trim(),
            Correo = (d.Correo ?? string.Empty).Trim().ToLowerInvariant(),
            TipoDocumento = Vacio(d.TipoDocumento)?.ToUpperInvariant(),
            NumeroDocumento = Vacio(d.NumeroDocumento)?.ToUpperInvariant(),
            Telefono = Vacio(d.Telefono)?.Replace(" ", string.Empty)
        };
    }

    public static void Validar(DatosCliente d, DateOnly hoy)
    {
        if (d.NombreCompleto.Length is < 3 or > 100)
            throw new ValidacionException("Escriba su nombre completo (entre 3 y 100 caracteres).");
        if (!EsCorreoValido(d.Correo))
            throw new ValidacionException("Escriba un correo electrónico válido.");

        if ((d.TipoDocumento is null) != (d.NumeroDocumento is null))
            throw new ValidacionException("Indique el tipo y el número de documento juntos.");
        if (d.TipoDocumento is not null && !TiposDocumento.Contains(d.TipoDocumento))
            throw new ValidacionException("Tipo de documento no válido.");
        if (d.TipoDocumento == "DNI" && (d.NumeroDocumento!.Length != 8 || !d.NumeroDocumento.All(char.IsAsciiDigit)))
            throw new ValidacionException("El DNI debe tener 8 dígitos.");
        if (d.NumeroDocumento is { Length: > 12 })
            throw new ValidacionException("El número de documento es demasiado largo.");

        if (d.Telefono is not null && (d.Telefono.Length is < 6 or > 15 || !d.Telefono.All(char.IsAsciiDigit)))
            throw new ValidacionException("El teléfono debe tener entre 6 y 15 dígitos, sin espacios ni signos.");

        if (d.FechaNacimiento is { } f && (f > hoy || f < new DateOnly(1900, 1, 1)))
            throw new ValidacionException("La fecha de nacimiento no es válida.");
    }

    internal static bool EsCorreoValido(string correo)
    {
        if (correo.Length is 0 or > 120 || correo.Contains(' ')) return false;
        try
        {
            var direccion = new MailAddress(correo);
            return direccion.Address == correo && direccion.Host.Contains('.');
        }
        catch (FormatException)
        {
            return false;
        }
    }
}
