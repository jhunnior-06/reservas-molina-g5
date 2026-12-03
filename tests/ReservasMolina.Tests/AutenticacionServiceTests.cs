using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Seguridad;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class AutenticacionServiceTests
{
    private sealed class CredencialesFalsas : ICredencialesRepositorio
    {
        public Credencial? Credencial { get; set; }
        public List<bool> Accesos { get; } = [];

        public Task<Credencial?> ObtenerAsync(string usuario, CancellationToken ct) =>
            Task.FromResult(Credencial is not null && Credencial.Usuario == usuario ? Credencial : null);

        public Task RegistrarAccesoAsync(string usuario, bool exitoso, CancellationToken ct)
        {
            Accesos.Add(exitoso);
            return Task.CompletedTask;
        }

        public List<(string Usuario, string Nombre, string Correo, string Hash)> Registrados { get; } = [];

        public Task RegistrarClienteAsync(string usuario, string apellidos, string nombres, string correo, string claveHash, CancellationToken ct)
        {
            Registrados.Add((usuario, $"{nombres} {apellidos}", correo, claveHash));
            return Task.CompletedTask;
        }
    }

    private static readonly string Hash = HashClaves.Crear("Molina#2026");

    [Fact]
    public async Task ClaveCorrecta_DevuelvePerfil()
    {
        var repo = new CredencialesFalsas { Credencial = new("cliente1", Hash, Perfil.Web, true, null) };
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.ValidarAsync("cliente1", "Molina#2026");

        Assert.True(r.Exitoso);
        Assert.Equal(Perfil.Web, r.Perfil);
        Assert.Equal(new[] { true }, repo.Accesos);
    }

    [Fact]
    public async Task ClaveIncorrecta_MensajeGenericoYRegistraFallo()
    {
        var repo = new CredencialesFalsas { Credencial = new("cliente1", Hash, Perfil.Web, true, null) };
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.ValidarAsync("cliente1", "otra");

        Assert.False(r.Exitoso);
        Assert.Equal(AutenticacionService.MensajeGenerico, r.Mensaje);
        Assert.Equal(new[] { false }, repo.Accesos);
    }

    [Fact]
    public async Task UsuarioInexistente_MismoMensajeGenerico()
    {
        var servicio = new AutenticacionService(new CredencialesFalsas(), TimeProvider.System);
        var r = await servicio.ValidarAsync("nadie", "Molina#2026");
        Assert.Equal(AutenticacionService.MensajeGenerico, r.Mensaje);
    }

    [Fact]
    public async Task CuentaBloqueada_NoPermiteIngresar()
    {
        var repo = new CredencialesFalsas
        {
            Credencial = new("cliente1", Hash, Perfil.Web, true, DateTime.UtcNow.AddMinutes(10))
        };
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.ValidarAsync("cliente1", "Molina#2026");

        Assert.False(r.Exitoso);
        Assert.Contains("bloqueada", r.Mensaje);
    }

    [Fact]
    public async Task Registrar_DatosValidos_CreaClienteWebConHash()
    {
        var repo = new CredencialesFalsas();
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        var r = await servicio.RegistrarClienteAsync(
            new NuevoCliente(" Ana.Quispe ", "Quispe Huamán", "Ana", "Ana@Correo.PE", "Huamanga2026", "Huamanga2026"));

        Assert.True(r.Exitoso);
        Assert.Equal(Perfil.Web, r.Perfil);
        var (usuario, _, correo, hash) = Assert.Single(repo.Registrados);
        Assert.Equal("ana.quispe", usuario);
        Assert.Equal("ana@correo.pe", correo);
        Assert.True(HashClaves.Verificar("Huamanga2026", hash));
    }

    [Theory]
    [InlineData("ab", "Quispe", "ana@correo.pe", "Huamanga2026", "Huamanga2026")]      // usuario corto
    [InlineData("ana q", "Quispe", "ana@correo.pe", "Huamanga2026", "Huamanga2026")]   // espacio en usuario
    [InlineData("anaq", "Q", "ana@correo.pe", "Huamanga2026", "Huamanga2026")]         // apellido corto
    [InlineData("anaq", "Quispe", "ana-correo", "Huamanga2026", "Huamanga2026")]       // correo inválido
    [InlineData("anaq", "Quispe", "ana@correo.pe", "huamanga", "huamanga")]            // clave débil
    [InlineData("anaq", "Quispe", "ana@correo.pe", "Huamanga2026", "Huamanga2027")]    // no coinciden
    public async Task Registrar_DatosInvalidos_NoLlegaALaBase(string usuario, string apellidos, string correo, string clave, string confirmar)
    {
        var repo = new CredencialesFalsas();
        var servicio = new AutenticacionService(repo, TimeProvider.System);

        await Assert.ThrowsAsync<ValidacionException>(() =>
            servicio.RegistrarClienteAsync(new NuevoCliente(usuario, apellidos, "Ana", correo, clave, confirmar)));
        Assert.Empty(repo.Registrados);
    }
}
