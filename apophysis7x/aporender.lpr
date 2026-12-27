{ Apophysis MS solo da riga di comando: stesse opzioni di "ApophysisMS --help".
  Su Windows e' un vero programma console, quindi adatto a script e .bat. }
program aporender;
{$ifdef MSWINDOWS}{$APPTYPE CONSOLE}{$endif}
{$R 'Resources/apophysis7x.res'}
uses
  {$ifdef UNIX}cthreads, cwstring, ConsoleOnly,{$endif} Interfaces, SysUtils, Forms,
  varHemisphere, varLog, varPolar2, varRings2, varFan2, varCross, varWedge, varEpispiral, varBwraps, varpdj,
  varJuliaN, varJuliaScope, varJulia3Djf, varJulia3Dz, varCurl, varCurl3D, varRadialBlur, varBlurCircle,
  varBlurZoom, varBlurPixelize, varFalloff2, varRectangles, varSplits, varSeparation, varBipolar, varLoonie,
  varEscher, varScry, varNGon, varFoci, varLazysusan, varMobius, varCrop, varElliptic, varWaves2, varAuger,
  varPreSpherical, varPreSinusoidal, varPreDisc, varPreBwraps, varPreCrop, varPreFalloff2, varPostBwraps,
  varPostCurl, varPostCurl3D, varPostCrop, varPostFalloff2, varGenericPlugin,
  ConsoleMode;
begin
  FormatSettings.DecimalSeparator := '.';
  PrepareConsole;
  Application.Initialize;
  Application.UpdateFormatSettings := False;
  Halt(RunConsole);
end.
