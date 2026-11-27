using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class PasajeroServiceTests
{
    [Fact]
    public void Normalizar_CodigoEnMinusculas_SeConvierte()
    {
        var (codigo, nombre) = PasajeroService.Normalizar(" p-26 ", "  Rosa Quispe ");
        Assert.Equal("P-26", codigo);
        Assert.Equal("Rosa Quispe", nombre);
    }

    [Theory]
    [InlineData("26", "Rosa Quispe")]
    [InlineData("P-", "Rosa Quispe")]
    [InlineData("P-26", "Ro")]
    public void Normalizar_DatosInvalidos_Falla(string codigo, string nombre) =>
        Assert.Throws<ValidacionException>(() => PasajeroService.Normalizar(codigo, nombre));
}
