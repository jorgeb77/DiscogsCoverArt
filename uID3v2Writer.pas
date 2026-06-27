unit uID3v2Writer;

{
  Unidad para incrustar carátulas (cover art) en archivos MP3.
  Manipula directamente el tag ID3v2 (versiones 2.3 y 2.4).

  Uso principal:
    EmbedCoverArt('cancion.mp3', ImageBytes, 'image/jpeg');
}

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections;

// Incrusta una imagen como carátula (Cover front) en un archivo MP3.
// AMP3File  : Ruta completa del archivo MP3
// AImageData: Bytes de la imagen (JPEG o PNG)
// AMimeType : 'image/jpeg' o 'image/png'
// Retorna True si la operación fue exitosa
function EmbedCoverArt(const AMP3File : string; const AImageData : TBytes;
                       const AMimeType : string) : Boolean;

// Lee el contenido de un frame de texto ID3v2 de un archivo MP3.
// AFrameID: identificador del frame (ej: 'TALB'=álbum, 'TPE1'=artista, 'TIT2'=título)
// Retorna el texto del frame o '' si no existe o no hay tag ID3v2
function ReadID3TextFrame(const AMP3File : string;
                          const AFrameID : string) : string;

implementation

const
  ID3_HEADER_SIZE = 10;    // Tamaño fijo del header ID3v2
  ID3_FRAME_HDR   = 10;    // Tamaño fijo del header de cada frame (v2.3+)
  COVER_PADDING   = 2048;  // Bytes de padding para futuras modificaciones
  APIC_FRAME_ID   = 'APIC'; // Identificador del frame de imagen

type
  // Estructura interna para representar un frame ID3v2
  TID3Frame = record
    FrameID : string;  // 4 caracteres (ej: 'TIT2', 'APIC')
    Flags   : Word;    // Flags del frame (2 bytes)
    Data    : TBytes;  // Contenido del frame (sin header)
  end;

// =============================================================================
// Funciones de conversión de enteros
// =============================================================================

// Convierte 4 bytes synchsafe a entero (usado en el header del tag)
// Un entero synchsafe nunca tiene el bit 7 activo en ningún byte
function SynchsafeToInt(const ABuf : TBytes; APos : Integer) : Integer;
begin
  Result := (Integer(ABuf[APos    ]) and $7F) shl 21
          or (Integer(ABuf[APos + 1]) and $7F) shl 14
          or (Integer(ABuf[APos + 2]) and $7F) shl 7
          or  (Integer(ABuf[APos + 3]) and $7F);
end;

// Convierte un entero a 4 bytes synchsafe
function IntToSynchsafe(AValue : Integer) : TBytes;
begin
  SetLength(Result, 4);
  Result[0] := (AValue shr 21) and $7F;
  Result[1] := (AValue shr 14) and $7F;
  Result[2] := (AValue shr 7 ) and $7F;
  Result[3] :=  AValue          and $7F;
end;

// Convierte 4 bytes big-endian a entero (tamaño de frames en ID3v2.3)
function BigEndianToInt(const ABuf : TBytes; APos : Integer) : Integer;
begin
  Result := (Integer(ABuf[APos    ]) shl 24)
          or (Integer(ABuf[APos + 1]) shl 16)
          or (Integer(ABuf[APos + 2]) shl 8 )
          or  Integer(ABuf[APos + 3]);
end;

// Escribe un entero de 4 bytes en formato big-endian en un stream
procedure WriteInt32BE(AStream : TMemoryStream; AValue : Integer);
var
  B : array[0..3] of Byte;
begin
  B[0] := (AValue shr 24) and $FF;
  B[1] := (AValue shr 16) and $FF;
  B[2] := (AValue shr 8 ) and $FF;
  B[3] :=  AValue          and $FF;
  AStream.WriteBuffer(B, 4);
end;

// Verifica que un Frame ID sea válido (4 letras mayúsculas o dígitos)
function IsValidFrameID(const AFrameID : string) : Boolean;
var
  i : Integer;
  C : Char;
begin
  Result := Length(AFrameID) = 4;
  if not Result then
    Exit;

  for i := 1 to 4 do
    begin
      C := AFrameID[i];
      if not (((C >= 'A') and (C <= 'Z')) or ((C >= '0') and (C <= '9'))) then
        begin
          Result := False;
          Exit;
        end;
    end;
end;

// =============================================================================
// Construcción del frame APIC (Attached Picture)
// =============================================================================

// Estructura del contenido del frame APIC:
//   [1 byte]  Encoding    : 0 = ISO-8859-1
//   [n bytes] MIME type   : "image/jpeg" o "image/png"
//   [1 byte]  Null        : terminador del MIME
//   [1 byte]  Picture type: 3 = Cover (front)
//   [1 byte]  Null        : descripción vacía (terminador)
//   [n bytes] Image data  : bytes de la imagen
function BuildAPICData(const AImageData : TBytes; const AMimeType : string) : TBytes;
var
  Stream    : TMemoryStream;
  MimeBytes : TBytes;
  B         : Byte;
begin
  Stream := TMemoryStream.Create;
  try
    // Encoding: 0 = ISO-8859-1
    B := 0;
    Stream.WriteBuffer(B, 1);

    // MIME type + terminador nulo
    MimeBytes := TEncoding.ANSI.GetBytes(AMimeType);
    Stream.WriteBuffer(MimeBytes[0], Length(MimeBytes));
    B := 0;
    Stream.WriteBuffer(B, 1);

    // Tipo de imagen: 3 = Cover (front)
    B := 3;
    Stream.WriteBuffer(B, 1);

    // Descripción: vacía + terminador nulo
    B := 0;
    Stream.WriteBuffer(B, 1);

    // Datos de la imagen
    if Length(AImageData) > 0 then
      Stream.WriteBuffer(AImageData[0], Length(AImageData));

    SetLength(Result, Stream.Size);
    Stream.Position := 0;
    Stream.ReadBuffer(Result[0], Stream.Size);
  finally
    Stream.Free;
  end;
end;

// =============================================================================
// Lectura de frames del tag ID3v2 existente
// =============================================================================

// Lee todos los frames del área de datos del tag (sin el header de 10 bytes).
// ATagData : Bytes del tag sin incluir el header de 10 bytes
// AVersion : Versión mayor del tag (3 = ID3v2.3, 4 = ID3v2.4)
function ReadID3Frames(const ATagData : TBytes; AVersion : Byte) : TList<TID3Frame>;
var
  Pos       : Integer;
  TagEnd    : Integer;
  Frame     : TID3Frame;
  IDBytes   : TBytes;
  FrameSize : Integer;
  FrameID   : string;
begin
  Result := TList<TID3Frame>.Create;

  Pos    := 0;
  TagEnd := Length(ATagData);

  while Pos + ID3_FRAME_HDR <= TagEnd do
    begin
      // Byte nulo = inicio del padding → fin de frames
      if ATagData[Pos] = 0 then
        Break;

      // Leer Frame ID (4 bytes ASCII)
      SetLength(IDBytes, 4);
      Move(ATagData[Pos], IDBytes[0], 4);
      FrameID := TEncoding.ANSI.GetString(IDBytes);
      Inc(Pos, 4);

      // Verificar que sea un Frame ID válido
      if not IsValidFrameID(FrameID) then
        Break;

      // Tamaño del frame según versión
      // ID3v2.3 → big-endian normal
      // ID3v2.4 → synchsafe
      if AVersion >= 4 then
        FrameSize := SynchsafeToInt(ATagData, Pos)
      else
        FrameSize := BigEndianToInt(ATagData, Pos);
      Inc(Pos, 4);

      // Flags del frame (2 bytes)
      Frame.Flags := (Word(ATagData[Pos]) shl 8) or Word(ATagData[Pos + 1]);
      Inc(Pos, 2);

      // Validar que el tamaño sea razonable
      if (FrameSize <= 0) or (Pos + FrameSize > TagEnd) then
        Break;

      // Leer datos del frame
      Frame.FrameID := FrameID;
      SetLength(Frame.Data, FrameSize);
      Move(ATagData[Pos], Frame.Data[0], FrameSize);
      Inc(Pos, FrameSize);

      Result.Add(Frame);
    end;
end;

// =============================================================================
// Construcción del tag ID3v2 completo
// =============================================================================

// Construye el tag ID3v2 completo listo para escribir al inicio del MP3.
// AFrames  : Lista de todos los frames a incluir
// AVersion : Versión del tag (3 = ID3v2.3, 4 = ID3v2.4)
function BuildID3Tag(AFrames : TList<TID3Frame>; AVersion : Byte) : TBytes;
var
  FrameStream : TMemoryStream;
  TagStream   : TMemoryStream;
  SizeBytes   : TBytes;
  FrameID     : TBytes;
  i           : Integer;
  B           : Byte;
  FlagHi      : Byte;
  FlagLo      : Byte;
begin
  FrameStream := TMemoryStream.Create;
  TagStream   := TMemoryStream.Create;
  try
    // ─── Escribir todos los frames ───────────────────────────────────────────
    for i := 0 to AFrames.Count - 1 do
      begin
        // Frame ID (4 bytes ASCII)
        FrameID := TEncoding.ANSI.GetBytes(AFrames[i].FrameID);
        FrameStream.WriteBuffer(FrameID[0], 4);

        // Tamaño del frame según versión
        if AVersion >= 4 then
          begin
            SizeBytes := IntToSynchsafe(Length(AFrames[i].Data));
            FrameStream.WriteBuffer(SizeBytes[0], 4);
          end
        else
          WriteInt32BE(FrameStream, Length(AFrames[i].Data));

        // Flags del frame (2 bytes)
        FlagHi := (AFrames[i].Flags shr 8) and $FF;
        FlagLo :=  AFrames[i].Flags         and $FF;
        FrameStream.WriteBuffer(FlagHi, 1);
        FrameStream.WriteBuffer(FlagLo, 1);

        // Datos del frame
        if Length(AFrames[i].Data) > 0 then
          FrameStream.WriteBuffer(AFrames[i].Data[0], Length(AFrames[i].Data));
      end;

    // ─── Agregar padding ─────────────────────────────────────────────────────
    B := 0;
    for i := 1 to COVER_PADDING do
      FrameStream.WriteBuffer(B, 1);

    // ─── Construir header del tag ────────────────────────────────────────────
    // Firma "ID3"
    B := Ord('I'); TagStream.WriteBuffer(B, 1);
    B := Ord('D'); TagStream.WriteBuffer(B, 1);
    B := Ord('3'); TagStream.WriteBuffer(B, 1);

    // Versión y revisión
    TagStream.WriteBuffer(AVersion, 1);
    B := 0;
    TagStream.WriteBuffer(B, 1);

    // Flags del tag
    B := 0;
    TagStream.WriteBuffer(B, 1);

    // Tamaño del tag en formato synchsafe (sin contar el header de 10 bytes)
    SizeBytes := IntToSynchsafe(FrameStream.Size);
    TagStream.WriteBuffer(SizeBytes[0], 4);

    // Agregar frames al tag
    FrameStream.Position := 0;
    TagStream.CopyFrom(FrameStream, FrameStream.Size);

    // Copiar resultado a TBytes
    SetLength(Result, TagStream.Size);
    TagStream.Position := 0;
    TagStream.ReadBuffer(Result[0], TagStream.Size);
  finally
    FrameStream.Free;
    TagStream.Free;
  end;
end;

// =============================================================================
// Lectura de frame de texto (función pública auxiliar)
// =============================================================================

// Lee el contenido de un frame de texto ID3v2 de un archivo MP3.
// Usa TFileStream para leer solo el área del tag (eficiente con archivos grandes).
// Soporta encodings: 0=ISO-8859-1, 1=UTF-16 con BOM, 2=UTF-16BE, 3=UTF-8
function ReadID3TextFrame(const AMP3File : string;
                          const AFrameID : string) : string;
var
  FS        : TFileStream;
  Header    : array[0..9] of Byte;
  TagSize   : Integer;
  Version   : Byte;
  TagData   : TBytes;
  Frames    : TList<TID3Frame>;
  i         : Integer;
  Encoding  : Byte;
  TextBytes : TBytes;
begin
  Result := '';

  if not TFile.Exists(AMP3File) then
    Exit;

  FS := TFileStream.Create(AMP3File, fmOpenRead or fmShareDenyNone);
  try
    // Necesitamos al menos 10 bytes para el header del tag
    if FS.Size < ID3_HEADER_SIZE then
      Exit;

    FS.ReadBuffer(Header, ID3_HEADER_SIZE);

    // Verificar firma ID3
    if (Header[0] <> Ord('I')) or
       (Header[1] <> Ord('D')) or
       (Header[2] <> Ord('3')) then
      Exit;

    Version := Header[3];

    // Decodificar tamaño synchsafe del tag (bytes 6-9)
    TagSize := ((Integer(Header[6]) and $7F) shl 21)
             or ((Integer(Header[7]) and $7F) shl 14)
             or ((Integer(Header[8]) and $7F) shl 7)
             or  (Integer(Header[9]) and $7F);

    if TagSize <= 0 then
      Exit;

    // Leer solo el área de datos del tag
    SetLength(TagData, TagSize);
    FS.ReadBuffer(TagData[0], TagSize);
  finally
    FS.Free;
  end;

  // Reutilizar la función interna de lectura de frames
  Frames := ReadID3Frames(TagData, Version);
  try
    for i := 0 to Frames.Count - 1 do
      begin
        if Frames[i].FrameID = AFrameID then
          begin
            // Los frames de texto tienen: 1 byte de encoding + texto
            if Length(Frames[i].Data) < 2 then
              Break;

            Encoding  := Frames[i].Data[0];
            TextBytes := Copy(Frames[i].Data, 1, Length(Frames[i].Data) - 1);

            case Encoding of
              0 : Result := TEncoding.ANSI.GetString(TextBytes);     // ISO-8859-1
              1 : Result := TEncoding.Unicode.GetString(TextBytes);   // UTF-16 con BOM
              2 : Result := TEncoding.BigEndianUnicode.GetString(TextBytes); // UTF-16BE
              3 : Result := TEncoding.UTF8.GetString(TextBytes);      // UTF-8
            else
                Result := TEncoding.ANSI.GetString(TextBytes);
            end;

            // Eliminar posible nulo terminal
            Result := Trim(Result.TrimRight([#0]));
            Break;
          end;
      end;
  finally
    Frames.Free;
  end;
end;

// =============================================================================
// Función pública principal
// =============================================================================

function EmbedCoverArt(const AMP3File : string; const AImageData : TBytes;
                       const AMimeType : string) : Boolean;
var
  FileData    : TBytes;
  AudioOffset : Integer;
  TagSize     : Integer;
  Version     : Byte;
  TagData     : TBytes;
  Frames      : TList<TID3Frame>;
  APICFrame   : TID3Frame;
  NewTag      : TBytes;
  TempFile    : string;
  FileStream  : TFileStream;
  i           : Integer;
  APICFound   : Boolean;
begin
  Result := False;

  if not TFile.Exists(AMP3File) then
    raise EFileNotFoundException.Create('Archivo no encontrado: ' + AMP3File);

  if Length(AImageData) = 0 then
    raise EArgumentException.Create('Los datos de imagen están vacíos');

  // Leer el archivo MP3 completo en memoria
  FileData := TFile.ReadAllBytes(AMP3File);

  // ─── Verificar si ya tiene tag ID3v2 ──────────────────────────────────────
  if (Length(FileData) >= ID3_HEADER_SIZE)
    and (FileData[0] = Ord('I'))
    and (FileData[1] = Ord('D'))
    and (FileData[2] = Ord('3')) then
    begin
      Version     := FileData[3];
      TagSize     := SynchsafeToInt(FileData, 6);
      AudioOffset := ID3_HEADER_SIZE + TagSize;

      SetLength(TagData, TagSize);
      if TagSize > 0 then
        Move(FileData[ID3_HEADER_SIZE], TagData[0], TagSize);
    end
  else
    begin
      // Sin tag existente → crear uno nuevo con versión 2.3
      Version     := 3;
      TagSize     := 0;
      AudioOffset := 0;
      SetLength(TagData, 0);
    end;

  // ─── Leer frames existentes ───────────────────────────────────────────────
  Frames := ReadID3Frames(TagData, Version);
  try
    // ─── Preparar frame APIC con la nueva imagen ──────────────────────────
    APICFrame.FrameID := APIC_FRAME_ID;
    APICFrame.Flags   := 0;
    APICFrame.Data    := BuildAPICData(AImageData, AMimeType);

    // Reemplazar APIC existente o agregar uno nuevo
    APICFound := False;
    for i := 0 to Frames.Count - 1 do
      begin
        if Frames[i].FrameID = APIC_FRAME_ID then
          begin
            Frames[i] := APICFrame;
            APICFound := True;
            Break;
          end;
      end;

    if not APICFound then
      Frames.Add(APICFrame);

    // ─── Construir nuevo tag ID3v2 ────────────────────────────────────────
    NewTag := BuildID3Tag(Frames, Version);

    // ─── Escribir archivo temporal en el mismo directorio ─────────────────
    // (mismo directorio garantiza que TFile.Move sea un rename, no una copia)
    TempFile := TPath.Combine(
      TPath.GetDirectoryName(AMP3File),
      TPath.GetFileNameWithoutExtension(AMP3File) + '_tmp.mp3'
    );

    try
      FileStream := TFileStream.Create(TempFile, fmCreate);
      try
        // 1. Nuevo tag ID3v2 con la carátula
        FileStream.WriteBuffer(NewTag[0], Length(NewTag));

        // 2. Datos de audio originales (desde donde terminaba el tag)
        if AudioOffset < Length(FileData) then
          FileStream.WriteBuffer(
            FileData[AudioOffset],
            Length(FileData) - AudioOffset
          );
      finally
        FileStream.Free;
      end;

      // Reemplazar el archivo original con el nuevo
      TFile.Delete(AMP3File);
      TFile.Move(TempFile, AMP3File);

      Result := True;

    except
      // Limpiar archivo temporal en caso de error
      if TFile.Exists(TempFile) then
        TFile.Delete(TempFile);
      raise;
    end;

  finally
    Frames.Free;
  end;
end;

end.
