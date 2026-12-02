using System.Globalization;

namespace ReservasMolina.Core.Comun;

/// <summary>Formato de montos en soles: "S/ 90.00".</summary>
public static class Moneda
{
    public static string Soles(decimal monto) =>
        "S/ " + monto.ToString("#,##0.00", CultureInfo.InvariantCulture);
}
