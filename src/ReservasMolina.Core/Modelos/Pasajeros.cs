namespace ReservasMolina.Core.Modelos;

/// <summary>Pasajero de demostración (datos ficticios).</summary>
public sealed record Pasajero(int PasajeroId, string Codigo, string Nombre, bool Activo);

/// <summary>Opción para elegir pasajero: solo código, sin nombre (canal web).</summary>
public sealed record PasajeroOpcion(int PasajeroId, string Codigo);
