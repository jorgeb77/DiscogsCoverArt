# 🎨 Discogs Cover Art

Aplicación de escritorio desarrollada en **Delphi 13.1 Florence** que permite buscar carátulas de álbumes en la base de datos de [Discogs](https://www.discogs.com) e incrustarlas directamente en archivos MP3 como tag ID3v2.

---

## 🎮 Características

### Gestión de archivos MP3

✅ Carga de archivos MP3 de forma **individual**, **múltiple** o por **carpeta completa**  
✅ Lista de archivos con soporte de **selección múltiple** para procesar varios MP3 a la vez  
✅ **Auto-completado inteligente**: al seleccionar un archivo, la app detecta automáticamente:
- **Artista** y **Track** desde el nombre del archivo (formato `Artista - Canción`)
- **Álbum** leyendo el frame `TALB` del tag ID3v2 del propio MP3

### Búsqueda en Discogs

✅ Búsqueda combinada por **Artista**, **Álbum** y/o **Track**  
✅ Búsqueda dinámica: solo se envían a la API los campos que tienen contenido  
✅ Resultados paginados con información detallada: año, país, formato, sello, género  
✅ Navegación entre páginas de resultados con botones `<` y `>`

### Vista previa

✅ Previsualización de la carátula al seleccionar un resultado  
✅ Información completa del release: título, año, país, formato, sello y género

### Incrustación de carátula

✅ Descarga de la imagen en **alta resolución** desde Discogs  
✅ Incrustación usando el estándar **ID3v2 (frame APIC)**  
✅ Compatible con **ID3v2.3** e **ID3v2.4**  
✅ Preserva todos los tags existentes del MP3 (título, artista, año, etc.)  
✅ **Procesamiento en lote**: incrusta la misma carátula en todos los archivos seleccionados de una sola operación

### Otras características

✅ Token de Discogs guardado localmente en archivo INI (no hay que ingresarlo cada vez)  
✅ Interfaz gráfica con componentes **DevExpress**  
✅ Todas las operaciones de red y escritura de archivos se ejecutan en **hilos de fondo** (`TTask`)

---

## 📦 Requisitos

| Componente | Versión |
|---|---|
| Delphi | 13.1 Florence |
| DevExpress | VCL (cualquier versión reciente) |
| Discogs User Token | Requerido (gratuito) |
| Conexión a Internet | Requerida para búsqueda y descarga |

---

## 🚀 Configuración Inicial

### 1. Crear una cuenta en Discogs (si no tienes)

1. Ir a [https://www.discogs.com](https://www.discogs.com)
2. Hacer clic en **"Register"** (esquina superior derecha)
3. Completar el registro con usuario, correo y contraseña
4. Confirmar el correo electrónico recibido

> Si ya tienes cuenta, inicia sesión directamente.

---

### 2. Obtener el User Token de Discogs

El **User Token** es una clave personal que permite que la aplicación acceda a la API de Discogs en tu nombre. Es **gratuito** y no expira.

**Pasos:**

1. Iniciar sesión en [www.discogs.com](https://www.discogs.com)
2. Hacer clic en tu **nombre de usuario** (esquina superior derecha) y seleccionar **Settings**
3. Dentro de Settings, ir a la pestaña **Developers**
   (o acceder directamente a `https://www.discogs.com/settings/developers`)
4. Localizar la sección **"Personal Access Token"**
5. Hacer clic en **"Generate new token"**
6. Se generará un token con este aspecto:
   ```
   AbCdEfGhIjKlMnOpQrStUvWxYz1234567890abcd
   ```
7. **Copiar el token** en ese momento — una vez que salgas de la página no podrás verlo de nuevo (pero siempre puedes generar uno nuevo)

> **Nota:** El token permite hasta **60 solicitudes por minuto** a la API, más que suficiente para uso personal.

---

### 3. Configurar la aplicación

1. Ejecutar `DiscogsCoverArt.exe`
2. Pegar el token en el campo **Token** (barra superior)
3. Hacer clic en **Guardar Token** 🔑

El token queda guardado en `DiscogsCoverArt.ini` (misma carpeta del ejecutable) y se carga automáticamente cada vez que inicies la aplicación.

```ini
[Configuracion]
Token=tu_token_aqui
```

---

## 🎯 Cómo Usar

### Flujo básico

```
1. Cargar archivos MP3
   → "Archivos..." → Seleccionar uno o varios archivos MP3
   → "Carpeta..."  → Cargar todos los MP3 de una carpeta
   → Al hacer clic en un archivo, los campos Artista, Track y Álbum
     se rellenan automáticamente desde el nombre del archivo y sus tags

2. Buscar la carátula
   → Revisa / ajusta los campos Artista, Álbum y/o Track
   → Clic en "Buscar"
   → La búsqueda es dinámica: solo se usan los campos con contenido

3. Seleccionar el resultado correcto
   → La vista previa muestra la carátula al seleccionar un release
   → Navegar entre páginas con [←] y [→] si hay muchos resultados

4. Seleccionar los archivos destino
   → En la lista de la izquierda, selecciona uno o varios archivos MP3
     (Ctrl+clic para selección múltiple)

5. Incrustar la carátula
   → Clic en "Incrustar Carátula"
   → Confirmar la operación
   → La carátula se incrusta en todos los archivos seleccionados
```

### Auto-completado desde el nombre del archivo

La app reconoce el formato `Artista - Nombre de la canción`:

| Nombre del archivo | Artista detectado | Track detectado |
|---|---|---|
| `Pink Floyd - Comfortably Numb.mp3` | Pink Floyd | Comfortably Numb |
| `Bobby Martinez - Salsa Jazz.mp3` | Bobby Martinez | Salsa Jazz |

> Si el archivo MP3 ya tiene el tag **Álbum (TALB)** en su metadata, el campo Álbum se rellena automáticamente.

---

## 📚 Estructura del Proyecto

```
DiscogsCoverArt/
│
├── DiscogsCoverArt.dpr      - Proyecto Delphi
│
├── uFrmMain.pas             - Formulario principal (UI + lógica)
├── uFrmMain.dfm             - Diseño visual del formulario (DevExpress)
│
├── uDiscogsAPI.pas          - Cliente de la API REST de Discogs
│                              → TDiscogsAPI
│                              → Search(), SearchByArtistAndAlbum()
│                              → GetReleaseImages(), DownloadImage()
│                              → TDiscogsSearchItem, TDiscogsImage
│                              → TDiscogsSearchResult, TDiscogsPagination
│
├── uID3v2Writer.pas         - Lectura y escritura de tags ID3v2 en MP3
│                              → EmbedCoverArt()     escritura frame APIC
│                              → ReadID3TextFrame()  lectura de frames de texto
│                              → Implementación manual, sin librerías externas
│
└── Iconos/                  - Iconos PNG utilizados en los botones
    └── png/
        └── 24px/              (y otras resoluciones: 16, 20, 32, 48, 64, 128)
```

---

## 🛠️ Detalles Técnicos

### Interfaz gráfica — DevExpress VCL

| Componente VCL estándar | Componente DevExpress |
|---|---|
| `TPanel` | `TdxPanel` |
| `TSplitter` | `TcxSplitter` |
| `TButton` | `TcxButton` |
| `TEdit` | `TcxTextEdit` |
| `TLabel` | `TcxLabel` |
| `TListBox` | `TcxListBox` |
| `TListView` | `TcxListView` |
| `TImage` | `TcxImage` |

### API de Discogs

- **Base URL:** `https://api.discogs.com`
- **Autenticación:** User Token via header `Authorization: Discogs token=...`
- **Límite de solicitudes:** 60 por minuto (autenticado)
- **Componentes usados:** `TRESTClient`, `TRESTRequest`, `TRESTResponse`
- **Parámetros de búsqueda:** `artist`, `release_title`, `track`, `type`, `page`, `per_page`
  (solo se envían los campos con contenido)

### Tag ID3v2 — Lectura y escritura

La app manipula directamente el tag ID3v2 del MP3 sin librerías externas.

**Lectura (`ReadID3TextFrame`):**
- Abre el archivo con `TFileStream` y lee solo el área del tag (eficiente)
- Soporta encodings: ISO-8859-1, UTF-16 con BOM, UTF-16 BE y UTF-8
- Usado para leer el frame `TALB` (álbum) al seleccionar un archivo

**Escritura (`EmbedCoverArt`) — frame APIC:**

```
[1 byte]  Encoding    → 0 = ISO-8859-1
[n bytes] MIME type   → "image/jpeg" o "image/png" (null-terminated)
[1 byte]  Tipo        → 3 = Cover (front)
[1 byte]  Descripción → vacía (null-terminated)
[n bytes] Imagen      → bytes del archivo JPEG/PNG
```

✅ Lee el tag existente preservando todos sus frames  
✅ Reemplaza o agrega el frame APIC con la nueva imagen  
✅ Reconstruye el tag y reescribe el archivo de forma segura (vía archivo temporal)

### Hilos de ejecución

Todas las operaciones de red y escritura de archivos se ejecutan en hilos separados usando `TTask` de `System.Threading`, manteniendo la UI siempre responsiva.

---

## ⚠️ Limitaciones Conocidas

- Soporte para **ID3v2.3** e **ID3v2.4** únicamente (no ID3v2.2, versión obsoleta)
- Imágenes en formato **JPEG** y **PNG** únicamente

---

## 📝 Licencia

Uso personal. Respeta los [Términos de uso de la API de Discogs](https://www.discogs.com/developers#page:home,header:home-api-terms-of-use).

---

**Desarrollado con ❤️ en Delphi 13.1 Florence**
