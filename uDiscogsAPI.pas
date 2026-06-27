unit uDiscogsAPI;

{
  Unidad para consumo de la API de Discogs v2.
  Permite buscar álbumes, obtener imágenes de releases y descargar carátulas.

  Requiere un User Token de Discogs:
    https://www.discogs.com/settings/developers → "Generate new token"

  Uso básico:
    var
      API       : TDiscogsAPI;
      Resultado : TDiscogsSearchResult;
    begin
      API := TDiscogsAPI.Create('TU_TOKEN_AQUI');
      try
        Resultado := API.SearchByArtistAndAlbum('Pink Floyd', 'The Wall');
      finally
        API.Free;
      end;
    end;
}

interface

uses
  System.SysUtils, System.JSON, REST.Client, REST.Types,
  System.Generics.Collections;

const
  DISCOGS_BASE_URL   = 'https://api.discogs.com';
  DISCOGS_USER_AGENT = 'DiscogsDelphiCoverApp/1.0';

type

  // Un ítem individual de los resultados de búsqueda
  TDiscogsSearchItem = record
    Id          : Integer;
    Title       : string;    // Formato: "Artista - Álbum"
    Year        : string;
    Thumb       : string;    // URL imagen pequeña (~150px), no requiere auth
    CoverImage  : string;    // URL imagen mayor resolución, requiere auth
    Country     : string;
    Format      : string;    // Ej: "Vinyl, LP"
    LabelName   : string;    // Ej: "Capitol Records"
    Genre       : string;    // Ej: "Rock"
    Style       : string;    // Ej: "Classic Rock, Prog Rock"
  end;

  // Una imagen de un release específico
  TDiscogsImage = record
    ImageType : string;    // 'primary' o 'secondary'
    Uri       : string;    // URL imagen completa (alta resolución)
    Uri150    : string;    // URL thumbnail 150x150
    Width     : Integer;
    Height    : Integer;
  end;

  // Información de paginación de los resultados
  TDiscogsPagination = record
    Page    : Integer;    // Página actual
    Pages   : Integer;    // Total de páginas
    PerPage : Integer;    // Resultados por página
    Items   : Integer;    // Total de resultados encontrados
  end;

  // Respuesta completa de una búsqueda
  TDiscogsSearchResult = record
    Pagination : TDiscogsPagination;
    Results    : TArray<TDiscogsSearchItem>;
  end;

  // Excepción específica para errores de la API
  EDiscogsAPIError = class(Exception);

  TDiscogsAPI = class
  private
    FClient    : TRESTClient;
    FRequest   : TRESTRequest;
    FResponse  : TRESTResponse;
    FUserToken : string;

    procedure PrepareRequest(const AResource : string);
    procedure CheckResponse;
    function ParseSearchResult(const AJSON : TJSONObject) : TDiscogsSearchResult;
    function ParseArrayToString(AVal : TJSONValue) : string;
    function SafeStr(AObj : TJSONObject; const AKey : string) : string;
    function SafeInt(AObj : TJSONObject; const AKey : string) : Integer;

  public
    constructor Create(const AUserToken : string);
    destructor Destroy; override;

    // Búsqueda general por texto libre
    // Ej: Search('Pink Floyd The Wall')
    function Search(
      const AQuery : string;
      APage        : Integer = 1;
      APerPage     : Integer = 25) : TDiscogsSearchResult;

    // Búsqueda específica por artista, álbum y/o canción (más precisa)
    // Ej: SearchByArtistAndAlbum('Pink Floyd', 'The Wall', 'Comfortably Numb')
    function SearchByArtistAndAlbum(
      const AArtist : string;
      const AAlbum  : string;
      const ATrack  : string  = '';
      APage         : Integer = 1;
      APerPage      : Integer = 25) : TDiscogsSearchResult;

    // Obtiene el array de imágenes de un release por su Id
    // El Id viene del campo TDiscogsSearchItem.Id
    function GetReleaseImages(AReleaseId : Integer) : TArray<TDiscogsImage>;

    // Descarga los bytes de una imagen desde su URL
    // Retorna los bytes listos para pasar a EmbedCoverArt de uID3v2Writer
    function DownloadImage(const AImageURL : string) : TBytes;

    property UserToken : string read FUserToken write FUserToken;
  end;

implementation

// =============================================================================
// Helpers privados de JSON
// =============================================================================

// Obtiene un string de un TJSONObject de forma segura (retorna '' si no existe)
function TDiscogsAPI.SafeStr(AObj : TJSONObject; const AKey : string) : string;
var
  Val : TJSONValue;
begin
  Result := '';
  Val    := AObj.GetValue(AKey);

  if Assigned(Val) and not (Val is TJSONNull) then
    Result := Val.Value;
end;

// Obtiene un integer de un TJSONObject de forma segura (retorna 0 si no existe)
function TDiscogsAPI.SafeInt(AObj : TJSONObject; const AKey : string) : Integer;
var
  Val : TJSONValue;
begin
  Result := 0;
  Val    := AObj.GetValue(AKey);

  if Assigned(Val) and not (Val is TJSONNull) then
    Result := StrToIntDef(Val.Value, 0);
end;

// Convierte un TJSONArray a string separado por comas
// Ej: ["Rock", "Electronic"] → "Rock, Electronic"
function TDiscogsAPI.ParseArrayToString(AVal : TJSONValue) : string;
var
  Arr : TJSONArray;
  i   : Integer;
begin
  Result := '';

  if not Assigned(AVal) or (AVal is TJSONNull) then
    Exit;

  // A veces viene como string en lugar de array
  if not (AVal is TJSONArray) then
    begin
      Result := AVal.Value;
      Exit;
    end;

  Arr := AVal as TJSONArray;
  for i := 0 to Arr.Count - 1 do
    begin
      if i > 0 then
        Result := Result + ', ';
      Result := Result + Arr.Items[i].Value;
    end;
end;

// =============================================================================
// Constructor / Destructor
// =============================================================================

constructor TDiscogsAPI.Create(const AUserToken : string);
begin
  inherited Create;

  FUserToken := AUserToken;

  FClient   := TRESTClient.Create(DISCOGS_BASE_URL);
  FRequest  := TRESTRequest.Create(nil);
  FResponse := TRESTResponse.Create(nil);

  FRequest.Client   := FClient;
  FRequest.Response := FResponse;

  // Indicar al servidor que aceptamos JSON
  FClient.Accept := 'application/json';
end;

destructor TDiscogsAPI.Destroy;
begin
  FResponse.Free;
  FRequest.Free;
  FClient.Free;
  inherited Destroy;
end;

// =============================================================================
// Métodos privados de request
// =============================================================================

// Prepara el request limpiando parámetros anteriores y configurando headers base
procedure TDiscogsAPI.PrepareRequest(const AResource : string);
begin
  FRequest.Params.Clear;
  FRequest.Resource := AResource;
  FRequest.Method   := TRESTRequestMethod.rmGET;

  // User-Agent: requerido por Discogs, identifica la aplicación
  FRequest.AddParameter(
    'User-Agent',
    DISCOGS_USER_AGENT,
    TRESTRequestParameterKind.pkHTTPHEADER,
    [poDoNotEncode]);

  // Autenticación con User Token
  FRequest.AddParameter(
    'Authorization',
    Format('Discogs token=%s', [FUserToken]),
    TRESTRequestParameterKind.pkHTTPHEADER,
    [poDoNotEncode]);
end;

// Verifica el código de respuesta HTTP y lanza excepción si hubo un error
procedure TDiscogsAPI.CheckResponse;
begin
  case FResponse.StatusCode of
    200 : ;  // OK, continuar

    401 :
      raise EDiscogsAPIError.Create(
        'No autorizado. Verifica tu User Token de Discogs.');

    403 :
      raise EDiscogsAPIError.Create(
        'Acceso denegado. Autenticación requerida para este endpoint.');

    404 :
      raise EDiscogsAPIError.Create(
        'Recurso no encontrado en Discogs.');

    429 :
      raise EDiscogsAPIError.Create(
        'Límite de solicitudes excedido (60/min). Espera un momento.');

  else
    raise EDiscogsAPIError.CreateFmt(
      'Error de la API de Discogs [%d]: %s',
      [FResponse.StatusCode, FResponse.Content]);
  end;
end;

// Parsea el TJSONObject de una respuesta de búsqueda
function TDiscogsAPI.ParseSearchResult(const AJSON : TJSONObject) : TDiscogsSearchResult;
var
  PagObj  : TJSONObject;
  ResArr  : TJSONArray;
  ItemObj : TJSONObject;
  Item    : TDiscogsSearchItem;
  i       : Integer;
begin
  // ─── Paginación ───────────────────────────────────────────────────────────
  PagObj := AJSON.GetValue('pagination') as TJSONObject;
  if Assigned(PagObj) then
    begin
      Result.Pagination.Page    := SafeInt(PagObj, 'page');
      Result.Pagination.Pages   := SafeInt(PagObj, 'pages');
      Result.Pagination.PerPage := SafeInt(PagObj, 'per_page');
      Result.Pagination.Items   := SafeInt(PagObj, 'items');
    end;

  // ─── Resultados ───────────────────────────────────────────────────────────
  ResArr := AJSON.GetValue('results') as TJSONArray;
  if not Assigned(ResArr) then
    begin
      SetLength(Result.Results, 0);
      Exit;
    end;

  SetLength(Result.Results, ResArr.Count);
  for i := 0 to ResArr.Count - 1 do
    begin
      ItemObj := ResArr.Items[i] as TJSONObject;

      Item.Id         := SafeInt(ItemObj, 'id');
      Item.Title      := SafeStr(ItemObj, 'title');
      Item.Year       := SafeStr(ItemObj, 'year');
      Item.Thumb      := SafeStr(ItemObj, 'thumb');
      Item.CoverImage := SafeStr(ItemObj, 'cover_image');
      Item.Country    := SafeStr(ItemObj, 'country');
      Item.Format     := ParseArrayToString(ItemObj.GetValue('format'));
      Item.LabelName  := ParseArrayToString(ItemObj.GetValue('label'));
      Item.Genre      := ParseArrayToString(ItemObj.GetValue('genre'));
      Item.Style      := ParseArrayToString(ItemObj.GetValue('style'));

      Result.Results[i] := Item;
    end;
end;

// =============================================================================
// Métodos públicos
// =============================================================================

function TDiscogsAPI.Search(
  const AQuery : string;
  APage        : Integer = 1;
  APerPage     : Integer = 25) : TDiscogsSearchResult;
var
  JSONObj : TJSONObject;
begin
  PrepareRequest('/database/search');

  FRequest.AddParameter('q',        AQuery,             TRESTRequestParameterKind.pkGETorPOST);
  FRequest.AddParameter('type',     'release',          TRESTRequestParameterKind.pkGETorPOST);
  FRequest.AddParameter('page',     IntToStr(APage),    TRESTRequestParameterKind.pkGETorPOST);
  FRequest.AddParameter('per_page', IntToStr(APerPage), TRESTRequestParameterKind.pkGETorPOST);

  FRequest.Execute;
  CheckResponse;

  JSONObj := FResponse.JSONValue as TJSONObject;
  if not Assigned(JSONObj) then
    raise EDiscogsAPIError.Create('Respuesta JSON inválida de Discogs');

  Result := ParseSearchResult(JSONObj);
end;

function TDiscogsAPI.SearchByArtistAndAlbum(
  const AArtist : string;
  const AAlbum  : string;
  const ATrack  : string  = '';
  APage         : Integer = 1;
  APerPage      : Integer = 25) : TDiscogsSearchResult;
var
  JSONObj : TJSONObject;
begin
  PrepareRequest('/database/search');

  if AArtist <> '' then
    FRequest.AddParameter('artist',        AArtist,  TRESTRequestParameterKind.pkGETorPOST);
  if AAlbum <> '' then
    FRequest.AddParameter('release_title', AAlbum,   TRESTRequestParameterKind.pkGETorPOST);
  if ATrack <> '' then
    FRequest.AddParameter('track',         ATrack,   TRESTRequestParameterKind.pkGETorPOST);

  FRequest.AddParameter('type',     'release',          TRESTRequestParameterKind.pkGETorPOST);
  FRequest.AddParameter('page',     IntToStr(APage),    TRESTRequestParameterKind.pkGETorPOST);
  FRequest.AddParameter('per_page', IntToStr(APerPage), TRESTRequestParameterKind.pkGETorPOST);

  FRequest.Execute;
  CheckResponse;

  JSONObj := FResponse.JSONValue as TJSONObject;
  if not Assigned(JSONObj) then
    raise EDiscogsAPIError.Create('Respuesta JSON inválida de Discogs');

  Result := ParseSearchResult(JSONObj);
end;

function TDiscogsAPI.GetReleaseImages(AReleaseId : Integer) : TArray<TDiscogsImage>;
var
  JSONObj : TJSONObject;
  ImgArr  : TJSONArray;
  ImgObj  : TJSONObject;
  Img     : TDiscogsImage;
  i       : Integer;
begin
  SetLength(Result, 0);

  PrepareRequest(Format('/releases/%d', [AReleaseId]));

  FRequest.Execute;
  CheckResponse;

  JSONObj := FResponse.JSONValue as TJSONObject;
  if not Assigned(JSONObj) then
    Exit;

  ImgArr := JSONObj.GetValue('images') as TJSONArray;
  if not Assigned(ImgArr) or (ImgArr.Count = 0) then
    Exit;

  SetLength(Result, ImgArr.Count);
  for i := 0 to ImgArr.Count - 1 do
    begin
      ImgObj := ImgArr.Items[i] as TJSONObject;

      Img.ImageType := SafeStr(ImgObj, 'type');
      Img.Uri       := SafeStr(ImgObj, 'uri');
      Img.Uri150    := SafeStr(ImgObj, 'uri150');
      Img.Width     := SafeInt(ImgObj, 'width');
      Img.Height    := SafeInt(ImgObj, 'height');

      Result[i] := Img;
    end;
end;

function TDiscogsAPI.DownloadImage(const AImageURL : string) : TBytes;
var
  ImgClient   : TRESTClient;
  ImgRequest  : TRESTRequest;
  ImgResponse : TRESTResponse;
begin
  SetLength(Result, 0);

  // Usamos un TRESTClient apuntando directamente a la URL completa de la imagen
  ImgClient   := TRESTClient.Create(AImageURL);
  ImgRequest  := TRESTRequest.Create(nil);
  ImgResponse := TRESTResponse.Create(nil);
  try
    ImgRequest.Client   := ImgClient;
    ImgRequest.Response := ImgResponse;
    ImgRequest.Method   := TRESTRequestMethod.rmGET;

    // User-Agent requerido también para la descarga de imágenes
    ImgRequest.AddParameter(
      'User-Agent',
      DISCOGS_USER_AGENT,
      TRESTRequestParameterKind.pkHTTPHEADER,
      [poDoNotEncode]);

    ImgRequest.Execute;

    if ImgResponse.StatusCode = 200 then
      Result := ImgResponse.RawBytes
    else
      raise EDiscogsAPIError.CreateFmt(
        'Error al descargar imagen [%d]: %s',
        [ImgResponse.StatusCode, AImageURL]);
  finally
    ImgResponse.Free;
    ImgRequest.Free;
    ImgClient.Free;
  end;
end;

end.
