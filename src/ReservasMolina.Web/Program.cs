using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.DataProtection.KeyManagement;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Seguridad;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Data.Infraestructura;
using ReservasMolina.Data.Repositorios;
using ReservasMolina.Web.Infraestructura;

// Utilidad: genera el hash de una clave para seg.UsuarioApp
//   dotnet run --project src/ReservasMolina.Web -- hash "NuevaClave"
if (args.Length == 2 && args[0] == "hash")
{
    Console.WriteLine(HashClaves.Crear(args[1]));
    return;
}

var builder = WebApplication.CreateBuilder(args);

// Vercel y otros entornos de contenedores indican el puerto en la variable PORT.
var puerto = Environment.GetEnvironmentVariable("PORT");
if (!string.IsNullOrWhiteSpace(puerto))
    builder.WebHost.UseUrls($"http://0.0.0.0:{puerto}");

// ---------- Configuración: cadenas de conexión por perfil (variables de entorno / user-secrets)
var conexiones = builder.Configuration.GetSection("ConnectionStrings").Get<OpcionesConexion>() ?? new OpcionesConexion();
builder.Services.AddSingleton(conexiones);
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton(new PoliticaReintento(maxIntentos: 3));

// ---------- Capa de datos
builder.Services.AddHttpContextAccessor();
builder.Services.AddScoped<IUsuarioActual, UsuarioActualHttp>();
builder.Services.AddScoped<FabricaConexiones>();
builder.Services.AddScoped<ISalidasRepositorio, SalidasRepositorio>();
builder.Services.AddScoped<IReservasRepositorio, ReservasRepositorio>();
builder.Services.AddScoped<IPasajerosRepositorio, PasajerosRepositorio>();
builder.Services.AddScoped<ISupervisionRepositorio, SupervisionRepositorio>();
builder.Services.AddScoped<ICredencialesRepositorio, CredencialesRepositorio>();
builder.Services.AddScoped<IClienteRepositorio, ClienteRepositorio>();
builder.Services.AddScoped<ILaboratorioRepositorio, LaboratorioRepositorio>();

// ---------- Capa de negocio
builder.Services.AddScoped<ExpiracionService>();
builder.Services.AddScoped<SalidaService>();
builder.Services.AddScoped<ReservaService>();
builder.Services.AddScoped<PasajeroService>();
builder.Services.AddScoped<SupervisionService>();
builder.Services.AddScoped<AutenticacionService>();
builder.Services.AddScoped<ClienteService>();
builder.Services.AddScoped<LaboratorioService>();

// ---------- Seguridad
// Las claves que cifran las cookies se guardan en la base (seg.ClaveProteccion) para que
// todas las instancias de la aplicación las compartan.
builder.Services.AddDataProtection().SetApplicationName("reservas-molina-g5");
if (!string.IsNullOrWhiteSpace(conexiones.Autenticacion))
{
    builder.Services.Configure<KeyManagementOptions>(o =>
        o.XmlRepository = new RepositorioClavesSql(conexiones.Autenticacion));
}

builder.Services
    .AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.LoginPath = "/Cuenta/Ingresar";
        o.LogoutPath = "/Cuenta/Salir";
        o.AccessDeniedPath = "/Cuenta/AccesoDenegado";
        o.ExpireTimeSpan = TimeSpan.FromHours(8);
        o.SlidingExpiration = true;
        o.Cookie.Name = "molina.sesion";
        o.Cookie.HttpOnly = true;
        o.Cookie.SameSite = SameSiteMode.Lax;
        o.Cookie.SecurePolicy = CookieSecurePolicy.SameAsRequest;
    });

builder.Services.AddAuthorizationBuilder()
    .AddPolicy(Politicas.Venta, p => p.RequireRole(nameof(Perfil.Boleteria), nameof(Perfil.Web)))
    .AddPolicy(Politicas.Boleteria, p => p.RequireRole(nameof(Perfil.Boleteria)))
    .AddPolicy(Politicas.Supervision, p => p.RequireRole(nameof(Perfil.Supervision)))
    .AddPolicy(Politicas.Cliente, p => p.RequireRole(nameof(Perfil.Web)));

builder.Services.AddRazorPages(o =>
{
    o.Conventions.AuthorizeFolder("/");
    o.Conventions.AllowAnonymousToFolder("/Cuenta");
    o.Conventions.AuthorizePage("/Cuenta/MisDatos", Politicas.Cliente);
    o.Conventions.AllowAnonymousToPage("/Error");
    o.Conventions.AuthorizeFolder("/Salidas", Politicas.Venta);
    o.Conventions.AuthorizeFolder("/Reservas", Politicas.Venta);
    o.Conventions.AuthorizeFolder("/Pasajeros", Politicas.Boleteria);
    o.Conventions.AuthorizeFolder("/Supervision", Politicas.Supervision);
    o.Conventions.AuthorizeFolder("/Laboratorio", Politicas.Supervision);
});

builder.Services.AddHealthChecks();

var app = builder.Build();

var faltantes = conexiones.Faltantes().ToList();
if (faltantes.Count > 0)
    app.Logger.LogWarning("Faltan cadenas de conexión: {Faltantes}. Revise la configuración.", string.Join(", ", faltantes));

if (!app.Environment.IsDevelopment())
    app.UseExceptionHandler("/Error");

// Cabeceras de seguridad básicas
app.Use(async (contexto, siguiente) =>
{
    var h = contexto.Response.Headers;
    h["X-Content-Type-Options"] = "nosniff";
    h["X-Frame-Options"] = "DENY";
    h["Referrer-Policy"] = "strict-origin-when-cross-origin";
    await siguiente();
});

app.UseStaticFiles();
app.UseRouting();
app.UseAuthentication();
app.UseAuthorization();

app.MapHealthChecks("/health");
app.MapRazorPages();

app.Run();
