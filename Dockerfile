# Imagen de la aplicación web para Vercel (Container runtime) o cualquier servicio de contenedores.
# Etapa 1: compilar y publicar con el SDK de .NET 10
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src

# Primero solo los proyectos, para aprovechar la caché de la restauración de paquetes
COPY Directory.Build.props ./
COPY src/ReservasMolina.Core/ReservasMolina.Core.csproj src/ReservasMolina.Core/
COPY src/ReservasMolina.Data/ReservasMolina.Data.csproj src/ReservasMolina.Data/
COPY src/ReservasMolina.Web/ReservasMolina.Web.csproj src/ReservasMolina.Web/
RUN dotnet restore src/ReservasMolina.Web/ReservasMolina.Web.csproj

COPY src/ src/
RUN dotnet publish src/ReservasMolina.Web/ReservasMolina.Web.csproj \
    -c Release --no-restore -o /app/publish /p:UseAppHost=false

# Etapa 2: imagen final solo con el runtime de ASP.NET Core
FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS final
WORKDIR /app
COPY --from=build /app/publish .

ENV ASPNETCORE_ENVIRONMENT=Production
# La aplicación escucha en $PORT (Vercel) o, si no existe, en el 8080 por defecto de la imagen.
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "ReservasMolina.Web.dll"]
