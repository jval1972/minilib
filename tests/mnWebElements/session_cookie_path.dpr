// Tests for the session/language cookie scope in WebElements.
//
// The session cookie must be scoped to a rooted module home path:
// * /        when the web module is the root module (empty BasePath)
// * /home    when the module alias is home
// It must never depend on the visited url and must always start with '/',
// otherwise the browser drops the cookie (defaults to the current directory)
// and the next request arrives with an empty session ID. With an empty
// session ID a schemaSession schema is not found, TmnwWeb.Attach returns nil
// and the websocket is disconnected right on the next page refresh.
program session_cookie_path;
{$ifdef fpc}
{$mode delphi}
{$endif}
uses
  SysUtils, mnUtils, mnTypes, mnWebElements, mnModules, mnWebModules;

type
  //* DoSetCookies is protected, expose it for the test
  TTestResponse = class(TmnwResponse)
  public
    procedure FlushCookies;
  end;

var
  Failed: Integer = 0;

procedure TTestResponse.FlushCookies;
begin
  DoSetCookies;
end;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if ACondition then
    WriteLn('ok   - ', AMessage)
  else
  begin
    WriteLn('FAIL - ', AMessage);
    Inc(Failed);
  end;
end;

//* TmnwContext.GetHomePath as implemented in mnWebElements
function HomePath(const BasePath: string): string;
begin
  Result := AddStartURL(RemoveEndURL(AddStartURL(BasePath)));
  if Result = '' then
    Result := URLDelimiter;
end;

var
  Web: TmnwWeb;
  Request: TwebRequest;
  Resp: TTestResponse;
  Home: string;
begin
  Web := TmnwWeb.Create(nil);
  Request := TwebRequest.Create(nil, nil);
  Resp := TTestResponse.Create(Request);
  try
    //* --- session age is a cookie max-age, in seconds ---
    Check(Web.SessionAge = 60 * 60, 'SessionAge default is one hour in seconds');

    //* --- the cookie path is the rooted module home ---
    Check(HomePath('') = '/', 'HomePath: root module is /');
    Check(HomePath('/') = '/', 'HomePath: rooted empty base path is /');
    Check(HomePath('home/') = '/home', 'HomePath: module alias is rooted');
    Check(HomePath('/home') = '/home', 'HomePath: already rooted base path');
    Check(HomePath('a/b/') = '/a/b', 'HomePath: nested base path');
    Check(HomePath('home/') = HomePath('home'), 'HomePath: trailing slash ignored');

    //* --- the cookie written for the session uses the home path ---
    Home := HomePath('home/');
    Resp.Session.Domain := '';
    Resp.Session.Path := Home;
    Resp.Session.Age := Web.SessionAge;
    Resp.Session.ID := 'abc';
    Resp.FlushCookies;
    Check(Resp.Cookies.Count = 1, 'DoSetCookies writes the session cookie');
    if Resp.Cookies.Count = 1 then
    begin
      Check(Pos('; Path=/home', Resp.Cookies.Items[0].GetText) > 0,
        'Session cookie is scoped to the module home');
      Check(Pos('; max-age=3600', Resp.Cookies.Items[0].GetText) > 0,
        'Session cookie max-age is in seconds');
    end;

    //* --- clear (logout) deletes the cookie on the same path ---
    Resp.Session.ID := '';
    Resp.FlushCookies;
    Check(Resp.Cookies.Count >= 1, 'Logout writes a deleting cookie');
    if Resp.Cookies.Count >= 1 then
      Check(Pos('; max-age=0', Resp.Cookies.Items[0].GetText) > 0,
        'Logout deletes the session cookie');
  finally
    Resp.Free;
    Request.Free;
    Web.Free;
  end;

  if Failed > 0 then
  begin
    WriteLn(Failed, ' test(s) failed');
    Halt(1);
  end;
  WriteLn('All tests passed');
end.
