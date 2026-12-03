namespace ReservasMolina.Core.Modelos;

/// <summary>Tipos de documento de identidad que acepta la boletería.</summary>
public static class TiposDocumento
{
    public const string Dni = "DNI";
    public const string CarneExtranjeria = "CE";
    public const string Pasaporte = "PAS";

    public static readonly IReadOnlyDictionary<string, string> Nombres = new Dictionary<string, string>
    {
        [Dni] = "DNI",
        [CarneExtranjeria] = "Carné de extranjería",
        [Pasaporte] = "Pasaporte"
    };
}

/// <summary>Datos que Boletería registra de un pasajero. El código P-n es opcional: si falta, lo genera la base.</summary>
public sealed record DatosPasajero(
    string? Codigo,
    string Apellidos,
    string Nombres,
    string TipoDocumento,
    string NumeroDocumento,
    string? Telefono,
    int? Edad);

/// <summary>Pasajero registrado. Los pasajeros de demostración antiguos pueden no tener documento ni edad.</summary>
public sealed record Pasajero(
    int PasajeroId,
    string Codigo,
    string Nombres,
    string? Apellidos,
    string? TipoDocumento,
    string? NumeroDocumento,
    string? Telefono,
    int? Edad,
    bool Activo)
{
    public string NombreCompleto => string.IsNullOrWhiteSpace(Apellidos) ? Nombres : $"{Apellidos}, {Nombres}";

    public string? Documento => NumeroDocumento is null ? null : $"{TipoDocumento} {NumeroDocumento}";

}

/// <summary>Opción para elegir pasajero: solo código, sin nombre (canal web).</summary>
public sealed record PasajeroOpcion(int PasajeroId, string Codigo);

/// <summary>Asiento que un pasajero tiene en una salida que todavía no parte.</summary>
public sealed record AsientoPasajero(int PasajeroId, long ReservaId, string Ruta, DateTime SaleUtc, short NumeroAsiento, int Piso, string Estado);
