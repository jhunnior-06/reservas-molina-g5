using ReservasMolina.Core.Abstracciones;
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
    public const string MensajeGenerico = "Usuario o clave incorrectos.";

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
}
