using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class ReservaServiceTests
{
    private static SolicitudReserva Solicitud(params (short Numero, int Pasajero)[] asientos) =>
        new(SalidaId: 1, SolicitanteId: 20, asientos.Select(a => new AsientoSolicitado(a.Numero, a.Pasajero)).ToList());

    [Fact]
    public void Validar_UnoODosAsientos_EsValido()
    {
        ReservaService.Validar(Solicitud((12, 20)));
        ReservaService.Validar(Solicitud((12, 20), (13, 21)));
    }

    [Fact]
    public void Validar_SinAsientos_Falla() =>
        Assert.Throws<ValidacionException>(() => ReservaService.Validar(Solicitud()));

    [Fact]
    public void Validar_TresAsientos_Falla() =>
        Assert.Throws<ValidacionException>(() => ReservaService.Validar(Solicitud((1, 20), (2, 21), (3, 22))));

    [Fact]
    public void Validar_AsientoRepetido_Falla() =>
        Assert.Throws<ValidacionException>(() => ReservaService.Validar(Solicitud((12, 20), (12, 21))));

    [Fact]
    public void Validar_SinPasajero_Falla() =>
        Assert.Throws<ValidacionException>(() => ReservaService.Validar(Solicitud((12, 20), (13, 0))));
}
