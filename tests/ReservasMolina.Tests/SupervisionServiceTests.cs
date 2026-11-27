using System.Text;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class SupervisionServiceTests
{
    [Fact]
    public void Csv_IncluyeCabeceraYFilas_EnHoraDeLima()
    {
        var eventos = new[]
        {
            new EventoAuditoria(1, 10, 2, "WEB", "cliente1 (app_web)", new DateTime(2026, 12, 3, 15, 0, 0, DateTimeKind.Utc),
                                "CREAR", null, "RETENIDA")
        };

        var texto = Encoding.UTF8.GetString(SupervisionService.GenerarCsvAuditoria(eventos)).TrimStart('﻿');
        var lineas = texto.Split(Environment.NewLine, StringSplitOptions.RemoveEmptyEntries);

        Assert.Equal(2, lineas.Length);
        Assert.StartsWith("EventoId;ReservaId", lineas[0]);
        Assert.Contains("2026-12-03 10:00:00", lineas[1]);   // 15:00 UTC = 10:00 en Lima
    }

    [Fact]
    public void Csv_EvitaInyeccionDeFormulas()
    {
        var eventos = new[]
        {
            new EventoAuditoria(1, 10, 2, "WEB", "=HYPERLINK(\"x\")", DateTime.UtcNow, "CREAR", null, "RETENIDA")
        };

        var texto = Encoding.UTF8.GetString(SupervisionService.GenerarCsvAuditoria(eventos));
        Assert.DoesNotContain(";=HYPERLINK", texto);
    }
}
