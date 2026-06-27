program DiscogsCoverArt;

uses
  Vcl.Forms,
  uFrmMain in 'uFrmMain.pas' {frmMain},
  uDiscogsAPI in 'uDiscogsAPI.pas',
  uID3v2Writer in 'uID3v2Writer.pas',
  DiscogsCoverArt.dxSettings in 'DiscogsCoverArt.dxSettings.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Discogs Cover Art';
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
