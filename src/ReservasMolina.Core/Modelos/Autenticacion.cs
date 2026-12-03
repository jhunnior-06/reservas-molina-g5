namespace ReservasMolina.Core.Modelos;

/// <summary>Datos de acceso guardados en seg.UsuarioApp. La clave solo existe como hash.</summary>
public sealed record Credencial(
    string Usuario,
    string ClaveHash,
    Perfil Perfil,
    bool Activo,
    DateTime? BloqueadoHastaUtc);

public sealed record ResultadoAutenticacion(bool Exitoso, string? Usuario, Perfil? Perfil, string? Mensaje)
{
    public static ResultadoAutenticacion Correcto(string usuario, Perfil perfil) => new(true, usuario, perfil, null);
    public static ResultadoAutenticacion Fallido(string mensaje) => new(false, null, null, mensaje);
}

/// <summary>Datos que escribe una persona al crear su cuenta de cliente en la página web.</summary>
public sealed record NuevoCliente(string Usuario, string Apellidos, string Nombres, string Correo, string Clave, string ConfirmarClave);

/// <summary>Datos personales que el cliente completa en "Mis datos" (los mismos que pide Boletería).</summary>
public sealed record DatosCliente(
    string Usuario,
    string Apellidos,
    string Nombres,
    string Correo,
    string? TipoDocumento,
    string? NumeroDocumento,
    string? Telefono,
    int? Edad);
