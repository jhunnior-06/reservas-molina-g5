using System.Net.Mail;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// "Mis datos" del cliente web: lectura y edición de su propia cuenta. Pide los mismos datos que
/// Boletería registra de un pasajero (apellidos, nombres, documento, teléfono y edad) más el correo.
/// La base vuelve a validar y solo cambia la cuenta de la sesión.
/// </summary>
public sealed class ClienteService
{
    private readonly IClienteRepositorio _repositorio;

    public ClienteService(IClienteRepositorio repositorio) => _repositorio = repositorio;

    public Task<DatosCliente?> ObtenerAsync(CancellationToken ct = default) => _repositorio.ObtenerMisDatosAsync(ct);

    public Task ActualizarAsync(DatosCliente datos, CancellationToken ct = default) =>
        _repositorio.ActualizarMisDatosAsync(Normalizar(datos), ct);

    /// <summary>Limpia y valida los datos. Lanza <see cref="ValidacionException"/> con un mensaje claro.</summary>
    public static DatosCliente Normalizar(DatosCliente d)
    {
        ArgumentNullException.ThrowIfNull(d);

        var correo = (d.Correo ?? string.Empty).Trim().ToLowerInvariant();
        if (!EsCorreoValido(correo))
            throw new ValidacionException("Escriba un correo electrónico válido.");

        var (tipo, numero) = DatosPersona.NormalizarDocumento(d.TipoDocumento, d.NumeroDocumento);

        return d with
        {
            Apellidos = DatosPersona.NormalizarNombre(d.Apellidos, "Los apellidos"),
            Nombres = DatosPersona.NormalizarNombre(d.Nombres, "Los nombres"),
            Correo = correo,
            TipoDocumento = tipo,
            NumeroDocumento = numero,
            Telefono = DatosPersona.NormalizarTelefono(d.Telefono),
            Edad = DatosPersona.ValidarEdad(d.Edad)
        };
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
