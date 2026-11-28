using System.Text.RegularExpressions;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Seguridad;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// Verifica usuario y clave contra seg.UsuarioApp. Devuelve siempre el mismo mensaje cuando
/// el usuario no existe o la clave es incorrecta, para no revelar qué cuentas existen.
/// Tras cinco intentos fallidos la base bloquea la cuenta 15 minutos.
/// </summary>
public sealed class AutenticacionService
{
    public const string MensajeGenerico = "Usuario o contraseña incorrectos.";

    private readonly ICredencialesRepositorio _credenciales;
    private readonly TimeProvider _reloj;

    public AutenticacionService(ICredencialesRepositorio credenciales, TimeProvider reloj)
    {
        _credenciales = credenciales;
        _reloj = reloj;
    }

    public async Task<ResultadoAutenticacion> ValidarAsync(string? usuario, string? clave, CancellationToken ct = default)
    {
        usuario = usuario?.Trim();
        if (string.IsNullOrEmpty(usuario) || string.IsNullOrEmpty(clave) || usuario.Length > 50)
            return ResultadoAutenticacion.Fallido(MensajeGenerico);

        var credencial = await _credenciales.ObtenerAsync(usuario, ct);

        if (credencial is null)
        {
            // Se calcula un hash igualmente para que la respuesta tarde lo mismo.
            HashClaves.Verificar(clave, HashClaves.HashFicticio);
            return ResultadoAutenticacion.Fallido(MensajeGenerico);
        }

        var ahora = _reloj.GetUtcNow().UtcDateTime;
        if (credencial.BloqueadoHastaUtc is { } hasta && hasta > ahora)
            return ResultadoAutenticacion.Fallido("La cuenta está bloqueada temporalmente por intentos fallidos. Intente más tarde.");

        var claveCorrecta = HashClaves.Verificar(clave, credencial.ClaveHash);
        if (!claveCorrecta || !credencial.Activo)
        {
            await _credenciales.RegistrarAccesoAsync(credencial.Usuario, exitoso: false, ct);
            return ResultadoAutenticacion.Fallido(MensajeGenerico);
        }

        await _credenciales.RegistrarAccesoAsync(credencial.Usuario, exitoso: true, ct);
        return ResultadoAutenticacion.Correcto(credencial.Usuario, credencial.Perfil);
    }

    private static readonly Regex FormatoUsuario = new("^[a-z0-9._]{4,30}$", RegexOptions.Compiled);

    /// <summary>
    /// Crea una cuenta de cliente web. Valida los datos aquí (mensajes claros para la persona)
    /// y la base vuelve a validar y garantiza que el usuario y el correo no se repitan.
    /// Siempre crea perfil Web: desde la página nadie puede crearse una cuenta de personal.
    /// </summary>
    public async Task<ResultadoAutenticacion> RegistrarClienteAsync(NuevoCliente datos, CancellationToken ct = default)
    {
        var usuario = (datos.Usuario ?? string.Empty).Trim().ToLowerInvariant();
        var nombre = (datos.NombreCompleto ?? string.Empty).Trim();
        var correo = (datos.Correo ?? string.Empty).Trim().ToLowerInvariant();
        var clave = datos.Clave ?? string.Empty;

        if (!FormatoUsuario.IsMatch(usuario))
            throw new ValidacionException("El usuario debe tener entre 4 y 30 caracteres: letras minúsculas, números, punto o guion bajo.");
        if (nombre.Length is < 3 or > 100)
            throw new ValidacionException("Escriba su nombre completo (entre 3 y 100 caracteres).");
        if (correo.Length > 120 || !ClienteService.EsCorreoValido(correo))
            throw new ValidacionException("Escriba un correo electrónico válido.");
        if (!EsClaveSegura(clave))
            throw new ValidacionException("La contraseña debe tener al menos 8 caracteres, con mayúsculas, minúsculas y números.");
        if (clave != datos.ConfirmarClave)
            throw new ValidacionException("Las contraseñas no coinciden.");

        await _credenciales.RegistrarClienteAsync(usuario, nombre, correo, HashClaves.Crear(clave), ct);
        return ResultadoAutenticacion.Correcto(usuario, Perfil.Web);
    }

    public static bool EsClaveSegura(string clave) =>
        clave.Length is >= 8 and <= 128
        && clave.Any(char.IsUpper)
        && clave.Any(char.IsLower)
        && clave.Any(char.IsDigit);
}
