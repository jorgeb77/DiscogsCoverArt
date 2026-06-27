unit uFrmMain;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.Threading,
  System.IOUtils, System.IniFiles, System.Types,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.FileCtrl, Vcl.Imaging.jpeg, Vcl.Imaging.pngimage,
  cxButtons, cxEdit, cxLabel, cxListBox, cxListView, cxImage,
  dxPanel, cxSplitter, cxControls, cxGraphics,
  uDiscogsAPI, uID3v2Writer, cxLookAndFeels, cxLookAndFeelPainters, cxGeometry,
  dxFramedControl, Vcl.Menus, cxContainer, Vcl.ComCtrls, cxCustomListBox,
  cxTextEdit;

type
  TfrmMain = class(TForm)
    // ── Barra inferior ──────────────────────────────────────────────────────
    pnlInferior        : TdxPanel;
    lblStatus          : TcxLabel;
    btnIncrustar       : TcxButton;
    // ── Panel superior (Token) ──────────────────────────────────────────────
    pnlTopo            : TdxPanel;
    lblToken           : TcxLabel;
    edtToken           : TcxTextEdit;
    btnSalvarToken     : TcxButton;
    // ── Barra de búsqueda ───────────────────────────────────────────────────
    pnlBusca           : TdxPanel;
    lblArtista         : TcxLabel;
    edtArtista         : TcxTextEdit;
    lblAlbum           : TcxLabel;
    edtAlbum           : TcxTextEdit;
    lblTrack           : TcxLabel;
    edtTrack           : TcxTextEdit;
    btnBuscar          : TcxButton;
    // ── Contenido principal ─────────────────────────────────────────────────
    pnlContenido       : TdxPanel;
    // Panel izquierdo: archivos MP3
    pnlArchivos        : TdxPanel;
    lblTituloArq       : TcxLabel;
    pnlBotonesArq      : TdxPanel;
    btnAgregarArchivos : TcxButton;
    btnAgregarCarpeta  : TcxButton;
    btnLimpiarArchivos : TcxButton;
    lbArchivos         : TcxListBox;
    Splitter1          : TcxSplitter;
    // Panel derecho: vista previa
    pnlPreview         : TdxPanel;
    lblVistaPrevia     : TcxLabel;
    imgPreview         : TcxImage;
    pnlInfoImagen      : TdxPanel;
    lblTitulo          : TcxLabel;
    lblAnyo            : TcxLabel;
    lblPais            : TcxLabel;
    lblFormato         : TcxLabel;
    lblSello           : TcxLabel;
    lblGenero          : TcxLabel;
    Splitter2          : TcxSplitter;
    // Panel central: resultados de búsqueda
    pnlResultados      : TdxPanel;
    pnlPaginacion      : TdxPanel;
    btnAnterior        : TcxButton;
    lblPagina          : TcxLabel;
    btnSiguiente       : TcxButton;
    lvResultados       : TcxListView;
    // Diálogos
    dlgAbrirMP3        : TOpenDialog;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnSalvarTokenClick(Sender: TObject);
    procedure btnAgregarArchivosClick(Sender: TObject);
    procedure btnAgregarCarpetaClick(Sender: TObject);
    procedure btnLimpiarArchivosClick(Sender: TObject);
    procedure lbArchivosClick(Sender: TObject);
    procedure btnBuscarClick(Sender: TObject);
    procedure btnAnteriorClick(Sender: TObject);
    procedure btnSiguienteClick(Sender: TObject);
    procedure btnIncrustarClick(Sender: TObject);
    procedure lvResultadosSelectItem(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure btnSalvarTokenMouseEnter(Sender: TObject);
    procedure btnSalvarTokenMouseLeave(Sender: TObject);

  private
    FPaginaAtual     : Integer;
    FTotalPaginas    : Integer;
    FBuscando        : Boolean;
    FUltimoResultado : TDiscogsSearchResult;
    FArquivosMP3     : TStringList;  // Rutas completas de los archivos MP3

    procedure AgregarArquivo(const ARuta : string);
    function  ParseArtista(const ANomeArquivo : string) : string;
    function  ParseTrack(const ANomeArquivo : string) : string;
    procedure AtualizarBtnIncrustar;
    procedure ExecutarBusca(APagina : Integer);
    procedure PopularLista(const AResult : TDiscogsSearchResult);
    procedure AtualizarPaginacao;
    procedure CarregarPreview(const AThumbURL : string);
    procedure LimparPreview;
    procedure MostrarInfoItem(const AItem : TDiscogsSearchItem);
    procedure StatusMsg(const AMensaje : string);
    function  ArquivoToken : string;
    procedure SalvarToken(const AToken : string);
    procedure CarregarToken;
    function  ObterToken : string;

  public
    { Public declarations }
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

// =============================================================================
// Inicialización y finalización
// =============================================================================

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FPaginaAtual  := 1;
  FTotalPaginas := 0;
  FBuscando     := False;
  FArquivosMP3  := TStringList.Create;

  CarregarToken;
  StatusMsg('Listo. Agrega archivos MP3 e ingresa tu Token de Discogs.');
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FArquivosMP3.Free;
end;

// =============================================================================
// Gestión del Token
// =============================================================================

function TfrmMain.ArquivoToken : string;
begin
  Result := TPath.Combine(
    TPath.GetDirectoryName(Application.ExeName),
    'DiscogsCoverArt.ini'
  );
end;

procedure TfrmMain.CarregarToken;
var
  Ini : TIniFile;
begin
  Ini := TIniFile.Create(ArquivoToken);
  try
    edtToken.Text := Ini.ReadString('Configuracion', 'Token', '');
  finally
    Ini.Free;
  end;
end;

procedure TfrmMain.SalvarToken(const AToken : string);
var
  Ini : TIniFile;
begin
  Ini := TIniFile.Create(ArquivoToken);
  try
    Ini.WriteString('Configuracion', 'Token', AToken);
  finally
    Ini.Free;
  end;
end;

function TfrmMain.ObterToken : string;
begin
  Result := Trim(edtToken.Text);
  if Result = '' then
    raise EDiscogsAPIError.Create(
      'Ingresa tu User Token de Discogs.' + sLineBreak +
      'Puedes generarlo en: www.discogs.com/settings/developers');
end;

procedure TfrmMain.btnSalvarTokenClick(Sender: TObject);
begin
  if Trim(edtToken.Text) = '' then
    begin
      MessageBox(Handle,
        'Ingresa tu User Token de Discogs antes de guardar.',
        'Token requerido',
        MB_OK or MB_ICONWARNING);
      edtToken.SetFocus;
      Exit;
    end;

  SalvarToken(Trim(edtToken.Text));
  MessageBox(Handle,
    'Token guardado correctamente.',
    'Token guardado',
    MB_OK or MB_ICONINFORMATION);
end;

procedure TfrmMain.btnSalvarTokenMouseEnter(Sender: TObject);
begin
  TcxButton(Sender).Font.Style := [TFontStyle.fsBold];
end;

procedure TfrmMain.btnSalvarTokenMouseLeave(Sender: TObject);
begin
  TcxButton(Sender).Font.Style := [];
end;

// =============================================================================
// Gestión de archivos MP3
// =============================================================================

// Agrega un archivo MP3 a la lista (evita duplicados)
procedure TfrmMain.AgregarArquivo(const ARuta : string);
begin
  if not TFile.Exists(ARuta) then
    Exit;

  if not ARuta.EndsWith('.mp3', True) then
    Exit;

  // Evitar duplicados
  if FArquivosMP3.IndexOf(ARuta) >= 0 then
    Exit;

  FArquivosMP3.Add(ARuta);
  lbArchivos.Items.Add(TPath.GetFileNameWithoutExtension(ARuta));
end;

procedure TfrmMain.btnAgregarArchivosClick(Sender: TObject);
var
  i : Integer;
begin
  if dlgAbrirMP3.Execute then
    begin
      for i := 0 to dlgAbrirMP3.Files.Count - 1 do
        AgregarArquivo(dlgAbrirMP3.Files[i]);

      StatusMsg(Format('%d archivo(s) MP3 en la lista.',
        [FArquivosMP3.Count]));
    end;
end;

procedure TfrmMain.btnAgregarCarpetaClick(Sender: TObject);
var
  Carpeta  : string;
  Archivos : TStringDynArray;
  Arquivo  : string;
  Agregados : Integer;
begin
  Carpeta := '';
  if not SelectDirectory('Seleccionar carpeta con archivos MP3', '', Carpeta) then
    Exit;

  Archivos  := TDirectory.GetFiles(Carpeta, '*.mp3', TSearchOption.soTopDirectoryOnly);
  Agregados := 0;

  for Arquivo in Archivos do
    begin
      AgregarArquivo(Arquivo);
      Inc(Agregados);
    end;

  if Agregados = 0 then
    MessageBox(Handle,
      PChar('No se encontraron archivos MP3 en:' + sLineBreak + Carpeta),
      'Sin archivos MP3',
      MB_OK or MB_ICONINFORMATION)
  else
    StatusMsg(Format('%d archivo(s) agregados. Total: %d',
      [Agregados, FArquivosMP3.Count]));
end;

procedure TfrmMain.btnLimpiarArchivosClick(Sender: TObject);
begin
  lbArchivos.Items.Clear;
  FArquivosMP3.Clear;
  AtualizarBtnIncrustar;
  StatusMsg('Lista de archivos limpiada.');
end;

// Al hacer clic en un archivo: auto-completar Artista, Track y Álbum (desde tag ID3v2)
procedure TfrmMain.lbArchivosClick(Sender: TObject);
var
  Idx         : Integer;
  NomeArquivo : string;
  Artista     : string;
  Track       : string;
  Album       : string;
begin
  AtualizarBtnIncrustar;

  Idx := lbArchivos.ItemIndex;
  if Idx < 0 then
    Exit;

  // Parsear artista y canción del nombre del archivo seleccionado
  // Formato esperado: "Artista - NombreCanción"
  NomeArquivo := TPath.GetFileNameWithoutExtension(FArquivosMP3[Idx]);

  Artista := ParseArtista(NomeArquivo);
  if Artista <> '' then
    edtArtista.Text := Artista;

  Track := ParseTrack(NomeArquivo);
  if Track <> '' then
    edtTrack.Text := Track;

  // Leer el frame TALB (álbum) del tag ID3v2 del archivo MP3
  Album := ReadID3TextFrame(FArquivosMP3[Idx], 'TALB');
  edtAlbum.Text := Album;
end;

// Extrae el nombre del artista del formato "Artista - NombreCanción"
function TfrmMain.ParseArtista(const ANomeArquivo : string) : string;
var
  Pos : Integer;
begin
  Pos := ANomeArquivo.IndexOf(' - ');
  if Pos > 0 then
    Result := Trim(ANomeArquivo.Substring(0, Pos))
  else
    Result := '';
end;

// Extrae el nombre de la canción del formato "Artista - NombreCanción"
function TfrmMain.ParseTrack(const ANomeArquivo : string) : string;
var
  Pos : Integer;
begin
  Pos := ANomeArquivo.IndexOf(' - ');
  if Pos >= 0 then
    Result := Trim(ANomeArquivo.Substring(Pos + 3))
  else
    Result := '';
end;

// =============================================================================
// Habilitación del botón Incrustar
// =============================================================================

procedure TfrmMain.AtualizarBtnIncrustar;
begin
  // SelCount funciona solo con MultiSelect activo.
  // ItemIndex >= 0 cubre ambos modos (single y multi select).
  btnIncrustar.Enabled :=
    ((lbArchivos.SelCount > 0) or (lbArchivos.ItemIndex >= 0)) and
    (lvResultados.Selected <> nil);
end;

// =============================================================================
// Búsqueda en la API de Discogs
// =============================================================================

procedure TfrmMain.btnBuscarClick(Sender: TObject);
begin
  if FBuscando then
    Exit;

  if (Trim(edtArtista.Text) = '') and (Trim(edtAlbum.Text) = '') then
    begin
      MessageBox(Handle,
        'Ingresa al menos el nombre del artista o del álbum para buscar.',
        'Campos requeridos',
        MB_OK or MB_ICONWARNING);
      edtArtista.SetFocus;
      Exit;
    end;

  FPaginaAtual := 1;
  ExecutarBusca(FPaginaAtual);
end;

procedure TfrmMain.ExecutarBusca(APagina : Integer);
var
  Token   : string;
  Artista : string;
  Album   : string;
  Track   : string;
begin
  try
    Token := ObterToken;
  except on E : Exception do
    begin
      MessageBox(Handle, PChar(E.Message), 'Token requerido', MB_OK or MB_ICONWARNING);
      edtToken.SetFocus;
      Exit;
    end;
  end;

  // Capturar valores del UI antes de entrar al thread
  Artista := Trim(edtArtista.Text);
  Album   := Trim(edtAlbum.Text);
  Track   := Trim(edtTrack.Text);

  FBuscando         := True;
  btnBuscar.Enabled := False;
  lvResultados.Items.Clear;
  LimparPreview;
  StatusMsg('Buscando en Discogs...');

  TTask.Run(
    procedure
    var
      API       : TDiscogsAPI;
      Resultado : TDiscogsSearchResult;
    begin
      API := TDiscogsAPI.Create(Token);
      try
        try
          if (Artista <> '') or (Album <> '') or (Track <> '') then
            Resultado := API.SearchByArtistAndAlbum(Artista, Album, Track, APagina)
          else
            Resultado := API.Search(Artista + ' ' + Album, APagina);

          TThread.Synchronize(nil,
            procedure
            begin
              FPaginaAtual  := Resultado.Pagination.Page;
              FTotalPaginas := Resultado.Pagination.Pages;
              PopularLista(Resultado);
              AtualizarPaginacao;

              if Resultado.Pagination.Items = 0 then
                StatusMsg('No se encontraron resultados.')
              else
                StatusMsg(Format('%d resultados encontrados  |  Página %d de %d',
                  [Resultado.Pagination.Items,
                   Resultado.Pagination.Page,
                   Resultado.Pagination.Pages]));
            end);

        except on E : Exception do
          TThread.Synchronize(nil,
            procedure
            begin
              StatusMsg('Error: ' + E.Message);
              MessageBox(Handle, PChar(E.Message), 'Error en la búsqueda',
                MB_OK or MB_ICONERROR);
            end);
        end;

      finally
        API.Free;
        TThread.Synchronize(nil,
          procedure
          begin
            FBuscando         := False;
            btnBuscar.Enabled := True;
          end);
      end;
    end);
end;

// =============================================================================
// Lista de resultados de búsqueda
// =============================================================================

procedure TfrmMain.PopularLista(const AResult : TDiscogsSearchResult);
var
  Item : TListItem;
  i    : Integer;
begin
  FUltimoResultado := AResult;

  lvResultados.Items.BeginUpdate;
  try
    lvResultados.Items.Clear;

    for i := 0 to Length(AResult.Results) - 1 do
      begin
        Item := lvResultados.Items.Add;
        Item.Caption := AResult.Results[i].Title;
        Item.SubItems.Add(AResult.Results[i].Year);
        Item.SubItems.Add(AResult.Results[i].Country);
        Item.SubItems.Add(AResult.Results[i].Format);
        Item.SubItems.Add(AResult.Results[i].LabelName);
        // Guardar índice para acceso rápido a FUltimoResultado
        Item.Data := Pointer(i);
      end;
  finally
    lvResultados.Items.EndUpdate;
  end;

  AtualizarBtnIncrustar;
end;

procedure TfrmMain.lvResultadosSelectItem(Sender: TObject; Item: TListItem;
  Selected: Boolean);
var
  Idx   : Integer;
  SItem : TDiscogsSearchItem;
begin
  AtualizarBtnIncrustar;

  if not Selected or not Assigned(Item) then
    Exit;

  Idx := Integer(NativeInt(Item.Data));
  if (Idx < 0) or (Idx >= Length(FUltimoResultado.Results)) then
    Exit;

  SItem := FUltimoResultado.Results[Idx];
  MostrarInfoItem(SItem);

  if SItem.Thumb <> '' then
    CarregarPreview(SItem.Thumb);
end;

// =============================================================================
// Panel de vista previa
// =============================================================================

procedure TfrmMain.MostrarInfoItem(const AItem : TDiscogsSearchItem);
begin
  lblTitulo.Caption  := AItem.Title;
  lblAnyo.Caption    := 'Año: '     + AItem.Year;
  lblPais.Caption    := 'País: '    + AItem.Country;
  lblFormato.Caption := 'Formato: ' + AItem.Format;
  lblSello.Caption   := 'Sello: '   + AItem.LabelName;
  lblGenero.Caption  := 'Género: '  + AItem.Genre;
end;

procedure TfrmMain.LimparPreview;
begin
  imgPreview.Picture.Assign(nil);
  lblTitulo.Caption  := '-';
  lblAnyo.Caption    := 'Año: -';
  lblPais.Caption    := 'País: -';
  lblFormato.Caption := 'Formato: -';
  lblSello.Caption   := 'Sello: -';
  lblGenero.Caption  := 'Género: -';
end;

procedure TfrmMain.CarregarPreview(const AThumbURL : string);
var
  Token : string;
begin
  Token := Trim(edtToken.Text);

  TTask.Run(
    procedure
    var
      API        : TDiscogsAPI;
      ImageBytes : TBytes;
      Stream     : TBytesStream;
      JPG        : TJPEGImage;
    begin
      API := TDiscogsAPI.Create(Token);
      try
        try
          ImageBytes := API.DownloadImage(AThumbURL);

          TThread.Synchronize(nil,
            procedure
            begin
              try
                Stream := TBytesStream.Create(ImageBytes);
                try
                  JPG := TJPEGImage.Create;
                  try
                    JPG.LoadFromStream(Stream);
                    imgPreview.Picture.Assign(JPG);
                  finally
                    JPG.Free;
                  end;
                finally
                  Stream.Free;
                end;
              except
                imgPreview.Picture.Assign(nil);
              end;
            end);

        except
          // Ignorar errores de descarga del thumbnail
        end;
      finally
        API.Free;
      end;
    end);
end;

// =============================================================================
// Paginación
// =============================================================================

procedure TfrmMain.AtualizarPaginacao;
begin
  lblPagina.Caption := Format('Página %d de %d',
    [FPaginaAtual, FTotalPaginas]);

  btnAnterior.Enabled  := FPaginaAtual > 1;
  btnSiguiente.Enabled := FPaginaAtual < FTotalPaginas;
end;

procedure TfrmMain.btnAnteriorClick(Sender: TObject);
begin
  if FBuscando or (FPaginaAtual <= 1) then
    Exit;

  Dec(FPaginaAtual);
  ExecutarBusca(FPaginaAtual);
end;

procedure TfrmMain.btnSiguienteClick(Sender: TObject);
begin
  if FBuscando or (FPaginaAtual >= FTotalPaginas) then
    Exit;

  Inc(FPaginaAtual);
  ExecutarBusca(FPaginaAtual);
end;

// =============================================================================
// Incrustar carátula en los archivos MP3 seleccionados
// =============================================================================

procedure TfrmMain.btnIncrustarClick(Sender: TObject);
var
  Idx            : Integer;
  SItem          : TDiscogsSearchItem;
  Token          : string;
  ArchivosDestino : TStringList;
  ArquivosCaptura : TArray<string>;
  i              : Integer;
begin
  if lvResultados.Selected = nil then
    begin
      MessageBox(Handle,
        'Selecciona un resultado de búsqueda primero.',
        'Selección requerida',
        MB_OK or MB_ICONWARNING);
      Exit;
    end;

  if (lbArchivos.SelCount = 0) and (lbArchivos.ItemIndex < 0) then
    begin
      MessageBox(Handle,
        'Selecciona al menos un archivo MP3 de la lista.',
        'Archivos requeridos',
        MB_OK or MB_ICONWARNING);
      Exit;
    end;

  // Obtener el release seleccionado
  Idx := Integer(NativeInt(lvResultados.Selected.Data));
  if (Idx < 0) or (Idx >= Length(FUltimoResultado.Results)) then
    Exit;

  SItem := FUltimoResultado.Results[Idx];

  // Recolectar archivos seleccionados en la lista
  ArchivosDestino := TStringList.Create;
  try
    // Modo MultiSelect: recolectar todos los ítems marcados
    for i := 0 to lbArchivos.Items.Count - 1 do
      if lbArchivos.Selected[i] then
        ArchivosDestino.Add(FArquivosMP3[i]);

    // Fallback para TcxListBox sin MultiSelect activo:
    // si ningún ítem fue recolectado via Selected[], usar el ítem con foco
    if (ArchivosDestino.Count = 0) and (lbArchivos.ItemIndex >= 0) then
      ArchivosDestino.Add(FArquivosMP3[lbArchivos.ItemIndex]);

    // Confirmar operación
    if MessageBox(Handle,
         PChar(Format(
           '¿Incrustar la carátula de:' + sLineBreak + sLineBreak +
           '"%s"' + sLineBreak + sLineBreak +
           'en %d archivo(s) MP3?',
           [SItem.Title, ArchivosDestino.Count])),
         'Confirmar operación',
         MB_YESNO or MB_ICONQUESTION) <> IDYES then
      Exit;

    // Capturar token y archivos antes del TTask
    try
      Token := ObterToken;
    except on E : Exception do
      begin
        MessageBox(Handle, PChar(E.Message), 'Token requerido', MB_OK or MB_ICONWARNING);
        Exit;
      end;
    end;

    // Copiar lista a array para captura en el closure del TTask
    SetLength(ArquivosCaptura, ArchivosDestino.Count);
    for i := 0 to ArchivosDestino.Count - 1 do
      ArquivosCaptura[i] := ArchivosDestino[i];

  finally
    ArchivosDestino.Free;
  end;

  btnIncrustar.Enabled := False;

  TTask.Run(
    procedure
    var
      API       : TDiscogsAPI;
      Images    : TArray<TDiscogsImage>;
      Imagen    : TDiscogsImage;
      ImgURL    : string;
      MimeType  : string;
      ImageData : TBytes;
      Arquivo   : string;
      NumOK     : Integer;
    begin
      API := TDiscogsAPI.Create(Token);
      try
        try
          // 1. Obtener imágenes del release
          TThread.Synchronize(nil,
            procedure
            begin
              StatusMsg(Format('Obteniendo imágenes del release "%s"...', [SItem.Title]));
            end);

          Images := API.GetReleaseImages(SItem.Id);

          // 2. Seleccionar imagen primaria
          ImgURL   := '';
          MimeType := 'image/jpeg';

          for Imagen in Images do
            begin
              if Imagen.ImageType = 'primary' then
                begin
                  ImgURL := Imagen.Uri;
                  Break;
                end;
            end;

          // Si no hay primaria, usar la primera disponible
          if (ImgURL = '') and (Length(Images) > 0) then
            ImgURL := Images[0].Uri;

          if ImgURL = '' then
            raise EDiscogsAPIError.Create(
              'No se encontraron imágenes para este release en Discogs.');

          if ImgURL.EndsWith('.png', True) then
            MimeType := 'image/png';

          // 3. Descargar imagen de alta resolución
          TThread.Synchronize(nil,
            procedure
            begin
              StatusMsg('Descargando imagen de alta resolución...');
            end);

          ImageData := API.DownloadImage(ImgURL);

          if Length(ImageData) = 0 then
            raise EDiscogsAPIError.Create('No se pudieron descargar los datos de la imagen.');

          // 4. Incrustar en cada archivo MP3 seleccionado
          NumOK := 0;
          for Arquivo in ArquivosCaptura do
            begin
              TThread.Synchronize(nil,
                procedure
                begin
                  StatusMsg(Format('Incrustando en: %s  (%d/%d)',
                    [TPath.GetFileName(Arquivo),
                     NumOK + 1,
                     Length(ArquivosCaptura)]));
                end);

              EmbedCoverArt(Arquivo, ImageData, MimeType);
              Inc(NumOK);
            end;

          // 5. Notificar éxito
          TThread.Synchronize(nil,
            procedure
            begin
              StatusMsg(Format('¡Carátula incrustada en %d archivo(s)!', [NumOK]));
              MessageBox(Handle,
                PChar(Format(
                  'Carátula incrustada correctamente en %d archivo(s).',
                  [NumOK])),
                'Operación exitosa',
                MB_OK or MB_ICONINFORMATION);
            end);

        except on E : Exception do
          TThread.Synchronize(nil,
            procedure
            begin
              StatusMsg('Error: ' + E.Message);
              MessageBox(Handle, PChar(E.Message),
                'Error al incrustar carátula',
                MB_OK or MB_ICONERROR);
            end);
        end;

      finally
        API.Free;
        TThread.Synchronize(nil,
          procedure
          begin
            AtualizarBtnIncrustar;
          end);
      end;
    end);
end;

// =============================================================================
// Utilitarios
// =============================================================================

procedure TfrmMain.StatusMsg(const AMensaje : string);
begin
  lblStatus.Caption := AMensaje;
end;

end.
