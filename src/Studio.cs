using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Xml;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Reflection;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;

static class Program {
 public static readonly string Data=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"BlackPinkStudio");
 public static readonly JavaScriptSerializer Json=new JavaScriptSerializer{MaxJsonLength=Int32.MaxValue};
 public static string ToolFolder {get{return Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);}}
 [STAThread] static int Main(string[] args){
  try{
   if(args.Length>0 && args[0]=="--verify-package"){string p=Extract(null);File.WriteAllText(Path.Combine(Data,"package-verification.json"),Json.Serialize(new{success=true,package=p,sha256=BuildInfo.PayloadHash}));return 0;}
   var app=new Application();var splash=new Window{Width=390,Height=170,WindowStyle=WindowStyle.None,ResizeMode=ResizeMode.NoResize,WindowStartupLocation=WindowStartupLocation.CenterScreen,Background=Brushes.Black,Foreground=new SolidColorBrush(Color.FromRgb(255,0,70)),Title="BlackPink Studio"};
   var stack=new StackPanel{Margin=new Thickness(28)};stack.Children.Add(new TextBlock{Text="BLACKPINK STUDIO",FontFamily=new FontFamily("Segoe UI"),FontSize=23,FontWeight=FontWeights.SemiBold});var text=new TextBlock{Text="Dein Design wird vorbereitet …",Margin=new Thickness(0,20,0,0)};stack.Children.Add(text);splash.Content=new Border{BorderBrush=new SolidColorBrush(Color.FromRgb(80,0,22)),BorderThickness=new Thickness(1),Child=stack};
   splash.Loaded+=delegate{Task.Run(delegate{try{string p=Extract(delegate(int n,string s){splash.Dispatcher.BeginInvoke((Action)delegate{text.Text=s+" "+n+" %";});});splash.Dispatcher.BeginInvoke((Action)delegate{var studio=new Studio(p);studio.Window.Show();splash.Close();if(args.Contains("--smoke-ui")){var timer=new DispatcherTimer{Interval=TimeSpan.FromSeconds(8)};timer.Tick+=delegate{timer.Stop();studio.Window.Close();};timer.Start();}});}catch(Exception e){splash.Dispatcher.BeginInvoke((Action)delegate{MessageBox.Show(e.Message,"BlackPink Studio");splash.Close();});}});};
   app.Run(splash);return 0;
  }catch(Exception e){MessageBox.Show(e.Message,"BlackPink Studio");return 1;}
 }
 public static string Extract(Action<int,string> progress){
  string folder=Path.Combine(Data,"Packages",BuildInfo.PayloadHash.Substring(0,20)),stamp=Path.Combine(folder,".package-complete");
  using(Stream stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("blackpink.payload")){
   if(stream==null)throw new IOException("Das Programmpaket fehlt.");using(var sha=SHA256.Create()){string hash=BitConverter.ToString(sha.ComputeHash(stream)).Replace("-","").ToLowerInvariant();if(hash!=BuildInfo.PayloadHash)throw new IOException("Das Programmpaket ist beschädigt.");}
   if(File.Exists(stamp)&&File.ReadAllText(stamp)==BuildInfo.PayloadHash)return folder;
   stream.Position=0;Directory.CreateDirectory(folder);string root=Path.GetFullPath(folder).TrimEnd('\\')+"\\";
   using(var zip=new ZipArchive(stream,ZipArchiveMode.Read,false)){int current=0;foreach(var e in zip.Entries){string target=Path.GetFullPath(Path.Combine(folder,e.FullName.Replace('/',Path.DirectorySeparatorChar)));if(!target.StartsWith(root,StringComparison.OrdinalIgnoreCase))throw new IOException("Ungültiger Paketpfad.");if(e.FullName.EndsWith("/")){Directory.CreateDirectory(target);continue;}Directory.CreateDirectory(Path.GetDirectoryName(target));using(var source=e.Open())using(var dest=File.Create(target))source.CopyTo(dest);current++;if(progress!=null && current%40==0)progress((int)(100L*current/zip.Entries.Count),"Paket wird entpackt …");}}
  }
  File.WriteAllText(stamp,BuildInfo.PayloadHash);return folder;
 }
 public static string Quote(string s){if(s==null)return "\"\"";var b=new StringBuilder("\"");int slash=0;foreach(char c in s){if(c=='\\'){slash++;continue;}if(c=='\"'){b.Append('\\',slash*2+1);b.Append(c);slash=0;continue;}b.Append('\\',slash);slash=0;b.Append(c);}b.Append('\\',slash*2);b.Append('"');return b.ToString();}
}

sealed class Studio {
 public readonly Window Window;
 readonly string package;readonly SolidColorBrush accent=new SolidColorBrush(Color.FromRgb(255,0,70));readonly SolidColorBrush muted=new SolidColorBrush(Color.FromRgb(164,143,152));
 readonly HashSet<string> selection=new HashSet<string>();List<Dictionary<string,object>> rows=new List<Dictionary<string,object>>();Dictionary<string,object> plan;
 readonly Dictionary<string,Button> nav=new Dictionary<string,Button>();readonly List<Border> cardControls=new List<Border>();
 string page="overview",statusFile,currentMode="",lastStatus="";bool busy,ready,loadingCards;Process process;DispatcherTimer poll;string[] logLines=new string[0];
 T C<T>(string name) where T:class{return Window.FindName(name) as T;}
 static Dictionary<string,object> D(object v){return (Dictionary<string,object>)v;}
 static string S(Dictionary<string,object> d,string key){return d.ContainsKey(key)&&d[key]!=null?Convert.ToString(d[key]):"";}
 static bool B(Dictionary<string,object> d,string key){return d.ContainsKey(key)&&d[key]!=null&&Convert.ToBoolean(d[key]);}
 static IEnumerable<object> A(object value){return value as object[]??(value is ArrayList?((ArrayList)value).ToArray():new object[0]);}
 public Studio(string folder){
  package=folder;using(var reader=XmlReader.Create(Path.Combine(package,"Studio.xaml"),new XmlReaderSettings{DtdProcessing=DtdProcessing.Prohibit})){Window=(Window)XamlReader.Load(reader);}
  Window.MinHeight=Math.Min(600,SystemParameters.WorkArea.Height-20);Window.Height=Math.Min(840,SystemParameters.WorkArea.Height-36);Window.Width=Math.Min(1180,SystemParameters.WorkArea.Width-36);
  C<Grid>("TitleBar").MouseLeftButtonDown+=delegate(object sender,MouseButtonEventArgs e){if(e.ClickCount==2){ToggleMaximize();return;}try{Window.DragMove();}catch(InvalidOperationException){}};
  C<Button>("Close").Click+=delegate{Window.Close();};C<Button>("Minimize").Click+=delegate{Window.WindowState=WindowState.Minimized;};C<Button>("Maximize").Click+=delegate{ToggleMaximize();};
  Window.Closing+=delegate(object sender,System.ComponentModel.CancelEventArgs e){if(busy&&currentMode!="Plan"){e.Cancel=true;SetStatus("Bitte den laufenden Vorgang abschließen lassen.");}};
  Window.SizeChanged+=delegate{SizeCards();};
  BindNav("overview","NavOverview");BindNav("windows","NavWindows");BindNav("apps","NavApps");BindNav("features","NavFeatures");BindNav("profiles","NavProfiles");BindNav("backups","NavBackups");
  C<Button>("SelectDefault").Click+=delegate{Preset(0);};C<Button>("SelectAll").Click+=delegate{Preset(1);};C<Button>("SelectNone").Click+=delegate{Preset(2);};C<TextBox>("Filter").TextChanged+=delegate{BuildCards();};
  C<Button>("Apply").Click+=delegate{if(selection.Count==0){SetStatus("Wähle mindestens eine Anpassung aus.");return;}StartEngine("Apply",true,null);};C<Button>("Rescan").Click+=delegate{StartEngine("Plan",false,null);};
  C<Button>("SaveProfile").Click+=delegate{SaveProfile();};C<Button>("LoadProfile").Click+=delegate{LoadProfile();};
  C<Button>("BrowseJd").Click+=delegate{using(var dialog=new System.Windows.Forms.FolderBrowserDialog{Description="JDownloader-Ordner mit Core.jar",SelectedPath=C<TextBox>("JdPath").Text}){if(dialog.ShowDialog()==System.Windows.Forms.DialogResult.OK){C<TextBox>("JdPath").Text=dialog.SelectedPath;StartEngine("Plan",false,null);}}};
  C<Button>("OpenBackupFolder").Click+=delegate{string p=Path.Combine(Program.Data,"Backups");Directory.CreateDirectory(p);Process.Start("explorer.exe",Program.Quote(p));};
  C<TextBlock>("StatusText").MouseLeftButtonDown+=delegate{if(logLines.Length>0)ShowLog();};
  C<ComboBox>("ThemeVariant").ItemsSource=new[]{"Black Pink 1","Black Pink 2","Black Pink 3","Black Pink 4"};C<ComboBox>("ThemeVariant").SelectedIndex=0;C<ComboBox>("TaskbarSide").ItemsSource=new[]{"Rechts","Links"};C<ComboBox>("TaskbarSide").SelectedIndex=0;
  poll=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(450)};poll.Tick+=Poll;
  Window.Loaded+=delegate{Navigate("overview");StartEngine("Plan",false,null);};
 }
 void ToggleMaximize(){Window.WindowState=Window.WindowState==WindowState.Maximized?WindowState.Normal:WindowState.Maximized;}
 void BindNav(string key,string id){var b=C<Button>(id);nav[key]=b;b.Click+=delegate{Navigate(key);};}
 void Navigate(string key){page=key;foreach(var n in nav){n.Value.Background=n.Key==key?new SolidColorBrush(Color.FromRgb(48,0,13)):Brushes.Transparent;n.Value.Foreground=n.Key==key?accent:muted;}
  C<ScrollViewer>("ComponentsView").Visibility=key=="profiles"||key=="backups"?Visibility.Collapsed:Visibility.Visible;C<ScrollViewer>("ProfilesView").Visibility=key=="profiles"?Visibility.Visible:Visibility.Collapsed;C<ScrollViewer>("BackupsView").Visibility=key=="backups"?Visibility.Visible:Visibility.Collapsed;C<Border>("Hero").Visibility=key=="overview"?Visibility.Visible:Visibility.Collapsed;
  string title="Dein Schwarz-Pink.",sub="Design auswählen. Anwenden. Jederzeit zurücknehmen.";switch(key){case "windows":title="Windows, wie du es magst.";sub="Fenster, Menüs, Taskleiste und Systemfarben.";break;case "apps":title="Deine Apps. Dein Stil.";sub="Pinke Symbole und gezielte App-Anpassungen.";break;case "features":title="Mehr als Farbe.";sub="Die Funktionen deines bisherigen Setups, einzeln auswählbar.";break;case "profiles":title="Dein Profil.";sub="Auswahl speichern, auf andere PCs mitnehmen und weiter anpassen.";break;case "backups":title="Ein Schritt zurück.";sub="Gesicherte Änderungen gezielt wiederherstellen.";BuildBackups();break;}
  C<TextBlock>("PageTitle").Text=title;C<TextBlock>("PageSubtitle").Text=sub;BuildCards();
 }
 string Category(string id){if(new[]{"mpc-icon","classic-mixer","jd-style","jd-progress","shortcuts","tray-icons"}.Contains(id))return "apps";if(new[]{"explorer-classic","taskbar-position","autohide-speed","volume","tray-layout","explorer-help","explorer-gpu","cursor","search-exclusions"}.Contains(id))return "features";return "windows";}
 void Preset(int mode){if(mode==1){C<ComboBox>("ThemeVariant").SelectedIndex=0;C<ComboBox>("TaskbarSide").SelectedIndex=0;C<CheckBox>("AutoHide").IsChecked=true;}selection.Clear();foreach(var r in rows)if(B(r,"available")&&((mode==1&&B(r,"snapshot"))||(mode==0&&B(r,"default"))))selection.Add(S(r,"id"));BuildCards();}
 void BuildCards(){if(rows.Count==0)return;loadingCards=true;var panel=C<WrapPanel>("Cards");panel.Children.Clear();cardControls.Clear();string filter=C<TextBox>("Filter").Text;
  foreach(var row in rows){string id=S(row,"id");if(page!="overview"&&page!=Category(id))continue;if(!String.IsNullOrEmpty(filter)&&(S(row,"name")+" "+S(row,"description")).IndexOf(filter,StringComparison.CurrentCultureIgnoreCase)<0)continue;
   var card=new Border{Background=new SolidColorBrush(Color.FromRgb(15,10,13)),BorderBrush=new SolidColorBrush(Color.FromRgb(49,20,32)),BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(10),Margin=new Thickness(0,0,12,12),Padding=new Thickness(18),Height=157};
   var grid=new Grid();grid.RowDefinitions.Add(new RowDefinition{Height=new GridLength(29)});grid.RowDefinitions.Add(new RowDefinition{Height=new GridLength(1,GridUnitType.Star)});grid.RowDefinitions.Add(new RowDefinition{Height=new GridLength(21)});
   var top=new Grid();top.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(1,GridUnitType.Star)});top.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(50)});var title=new TextBlock{Text=S(row,"name"),FontSize=14,FontWeight=FontWeights.SemiBold,TextTrimming=TextTrimming.CharacterEllipsis,Margin=new Thickness(0,1,7,0),ToolTip=S(row,"name")};top.Children.Add(title);
   var toggle=new ToggleButton{Style=(Style)Window.FindResource("Switch"),IsChecked=selection.Contains(id),IsEnabled=B(row,"available")&&!busy,Tag=id,VerticalAlignment=VerticalAlignment.Top,ToolTip="Zur Auswahl hinzufügen oder aus der Auswahl entfernen"};Grid.SetColumn(toggle,1);toggle.Checked+=delegate{if(!loadingCards){selection.Add(id);UpdateSelection();}};toggle.Unchecked+=delegate{if(!loadingCards){selection.Remove(id);UpdateSelection();}};top.Children.Add(toggle);grid.Children.Add(top);
   var desc=new TextBlock{Text=S(row,"description"),Foreground=muted,FontSize=11,TextWrapping=TextWrapping.Wrap,TextTrimming=TextTrimming.CharacterEllipsis,MaxHeight=42,Margin=new Thickness(0,7,0,5),ToolTip=S(row,"description")};Grid.SetRow(desc,1);grid.Children.Add(desc);
   var badge=new TextBlock{Text=B(row,"available")?"●  Bereit":S(row,"status"),FontSize=10,Foreground=B(row,"available")?accent:muted,ToolTip=S(row,"status"),TextTrimming=TextTrimming.CharacterEllipsis};Grid.SetRow(badge,2);grid.Children.Add(badge);card.Child=grid;card.ToolTip=S(row,"status");panel.Children.Add(card);cardControls.Add(card);
  }
  loadingCards=false;SizeCards();UpdateSelection();
 }
 void SizeCards(){double width=C<ScrollViewer>("ComponentsView").ActualWidth;if(width<400)width=900;foreach(var card in cardControls)card.Width=Math.Max(280,(width-22)/2-12);}
 void UpdateSelection(){C<TextBlock>("SelectionText").Text=(selection.Contains("wallpaper")&&selection.Contains("desktop-black"))?"Schwarzen Desktop oder Hintergrundbild auswählen.":selection.Count+" ausgewählt · Änderungen erst nach Anwenden.";C<Button>("Apply").IsEnabled=ready&&!busy&&selection.Count>0&&!(selection.Contains("wallpaper")&&selection.Contains("desktop-black"));}
 void SetStatus(string text){C<TextBlock>("StatusText").Text=text;C<TextBlock>("StatusText").ToolTip=text;}
 void SetBusy(bool value){busy=value;foreach(string id in new[]{"Apply","Rescan","SelectDefault","SelectAll","SelectNone","SaveProfile","LoadProfile","BrowseJd","ThemeVariant","TaskbarSide","AutoHide","JdPath"})C<UIElement>(id).IsEnabled=!value;foreach(var card in cardControls){var grid=(Grid)card.Child;var header=(Grid)grid.Children[0];var toggle=(ToggleButton)header.Children[1];var row=rows.FirstOrDefault(r=>S(r,"id")==Convert.ToString(toggle.Tag));toggle.IsEnabled=!value&&row!=null&&B(row,"available");}UpdateSelection();}
 Dictionary<string,object> Request(){return new Dictionary<string,object>{{"targetSid",WindowsIdentity.GetCurrent().User.Value},{"components",selection.ToArray()},{"jdownloaderPath",C<TextBox>("JdPath").Text},{"themeVariant",C<ComboBox>("ThemeVariant").SelectedIndex+1},{"taskbarSide",C<ComboBox>("TaskbarSide").SelectedIndex==0?"right":"left"},{"autoHide",C<CheckBox>("AutoHide").IsChecked==true},{"toolFolder",Program.ToolFolder},{"searchFolder",C<TextBox>("SearchFolder").Text}};}
 void StartEngine(string mode,bool elevated,string backup){if(busy)return;try{
  string folder=Path.Combine(Program.Data,"Requests");Directory.CreateDirectory(folder);string request=Path.Combine(folder,Guid.NewGuid().ToString("N")+".json");statusFile=request+".status.json";var values=Request();if(backup!=null)values["backupPath"]=backup;File.WriteAllText(request,Program.Json.Serialize(values),new UTF8Encoding(false));
  string shell=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"System32","WindowsPowerShell","v1.0","powershell.exe");string args="-NoProfile -STA -ExecutionPolicy Bypass -File "+Program.Quote(Path.Combine(package,"Engine.ps1"))+" -Mode "+mode+" -RequestPath "+Program.Quote(request)+" -StatusPath "+Program.Quote(statusFile);var info=new ProcessStartInfo(shell,args){WorkingDirectory=package,UseShellExecute=elevated,CreateNoWindow=true,WindowStyle=ProcessWindowStyle.Hidden};if(elevated)info.Verb="runas";
  currentMode=mode;lastStatus="";SetBusy(true);SetStatus(mode=="Plan"?"Paket und Voraussetzungen werden geprüft …":"Änderungen werden gesichert und angewendet …");C<ProgressBar>("Progress").Value=0;process=Process.Start(info);poll.Start();
 }catch(System.ComponentModel.Win32Exception e){SetBusy(false);SetStatus(e.NativeErrorCode==1223?"Administratorfreigabe abgebrochen. Keine Anpassung angewendet.":e.Message);}catch(Exception e){SetBusy(false);SetStatus(e.Message);}}
 void Poll(object sender,EventArgs e){try{
  if(File.Exists(statusFile)){string json=File.ReadAllText(statusFile);if(json!=lastStatus){lastStatus=json;var state=D(Program.Json.DeserializeObject(json));SetStatus(S(state,"message"));if(state.ContainsKey("log"))logLines=A(state["log"]).Select(v=>Convert.ToString(v)).ToArray();int total=state.ContainsKey("total")?Convert.ToInt32(state["total"]):0,done=state.ContainsKey("completed")?Convert.ToInt32(state["completed"]):0;if(total>0)C<ProgressBar>("Progress").Value=Math.Min(100,100*done/total);if(S(state,"state")=="plan"&&state.ContainsKey("plan"))LoadPlan(D(state["plan"]));if(S(state,"state")=="complete"&&B(state,"restart"))SetStatus(S(state,"message")+" Neustart / Theme-Fortsetzung nötig.");}}
  if(process!=null&&process.HasExited){poll.Stop();int exit=process.ExitCode;if(!File.Exists(statusFile))SetStatus("Vorgang konnte nicht gestartet werden (Code "+exit+").");else if(exit==0&&currentMode!="Plan")C<ProgressBar>("Progress").Value=100;process.Dispose();process=null;SetBusy(false);if(currentMode!="Plan")BuildBackups();}
 }catch(IOException){}catch(InvalidOperationException){}catch(Exception ex){poll.Stop();SetBusy(false);SetStatus(ex.Message);}}
 void LoadPlan(Dictionary<string,object> value){bool first=!ready;plan=value;rows=A(plan["rows"]).Select(D).ToList();if(first){foreach(var r in rows)if(B(r,"available")&&B(r,"default"))selection.Add(S(r,"id"));TryLastProfile();}selection.RemoveWhere(id=>!rows.Any(r=>S(r,"id")==id&&B(r,"available")));ready=true;if(String.IsNullOrEmpty(C<TextBox>("JdPath").Text))C<TextBox>("JdPath").Text=S(plan,"jdownloader");C<TextBlock>("BuildLabel").Text="Windows "+S(plan,"build")+" · "+S(plan,"architecture")+"\nStudio "+S(plan,"version");C<TextBlock>("ReadyBadge").Text=rows.Count(r=>B(r,"available"))+" / "+rows.Count+" BEREIT";BuildCards();SetStatus("Prüfung abgeschlossen. Dein aktuelles Design wurde nicht verändert.");}
 Dictionary<string,object> ProfileData(){return new Dictionary<string,object>{{"schema",1},{"product","BlackPink Studio"},{"components",selection.ToArray()},{"themeVariant",C<ComboBox>("ThemeVariant").SelectedIndex+1},{"taskbarSide",C<ComboBox>("TaskbarSide").SelectedIndex==0?"right":"left"},{"autoHide",C<CheckBox>("AutoHide").IsChecked==true}};}
 void ApplyProfile(Dictionary<string,object> data){selection.Clear();if(data.ContainsKey("components"))foreach(var v in A(data["components"])){string id=Convert.ToString(v);if(rows.Any(r=>S(r,"id")==id&&B(r,"available")))selection.Add(id);}if(data.ContainsKey("themeVariant")){int v=Convert.ToInt32(data["themeVariant"]);if(v>=1&&v<=4)C<ComboBox>("ThemeVariant").SelectedIndex=v-1;}if(data.ContainsKey("taskbarSide"))C<ComboBox>("TaskbarSide").SelectedIndex=S(data,"taskbarSide")=="left"?1:0;if(data.ContainsKey("autoHide"))C<CheckBox>("AutoHide").IsChecked=B(data,"autoHide");BuildCards();}
 void TryLastProfile(){string p=Path.Combine(Program.Data,"last-profile.json");try{if(File.Exists(p))ApplyProfile(D(Program.Json.DeserializeObject(File.ReadAllText(p))));}catch{}}
 void SaveProfile(){var dialog=new Microsoft.Win32.SaveFileDialog{Title="BlackPink Profil speichern",Filter="BlackPink Profil|*.blackpink.json",FileName="Mein-Schwarz-Pink.blackpink.json"};if(dialog.ShowDialog(Window)==true){var json=Program.Json.Serialize(ProfileData());File.WriteAllText(dialog.FileName,json,new UTF8Encoding(false));Directory.CreateDirectory(Program.Data);File.WriteAllText(Path.Combine(Program.Data,"last-profile.json"),json,new UTF8Encoding(false));SetStatus("Profil gespeichert. Enthält keine Konten, Downloads oder Benutzerpfade.");}}
 void LoadProfile(){var dialog=new Microsoft.Win32.OpenFileDialog{Title="BlackPink Profil laden",Filter="BlackPink Profil|*.blackpink.json;*.json"};if(dialog.ShowDialog(Window)==true)try{ApplyProfile(D(Program.Json.DeserializeObject(File.ReadAllText(dialog.FileName))));SetStatus("Profil geladen. Auswahl prüfen und Anwenden wählen.");}catch(Exception e){SetStatus("Profil konnte nicht geladen werden: "+e.Message);}}
 void BuildBackups(){var panel=C<StackPanel>("BackupCards");panel.Children.Clear();string folder=Path.Combine(Program.Data,"Backups");if(!Directory.Exists(folder)){panel.Children.Add(new TextBlock{Text="Noch keine Änderungen angewendet.",Foreground=muted});return;}foreach(string dir in Directory.GetDirectories(folder).OrderByDescending(v=>v)){
  string journal=Path.Combine(dir,"journal.json");if(!File.Exists(journal))continue;try{var data=D(Program.Json.DeserializeObject(File.ReadAllText(journal)));var card=new Border{Background=new SolidColorBrush(Color.FromRgb(18,11,15)),BorderBrush=new SolidColorBrush(Color.FromRgb(59,23,33)),BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(10),Padding=new Thickness(18),Margin=new Thickness(0,0,0,12)};var grid=new Grid();grid.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(1,GridUnitType.Star)});grid.ColumnDefinitions.Add(new ColumnDefinition{Width=GridLength.Auto});var texts=new StackPanel();texts.Children.Add(new TextBlock{Text=S(data,"created"),FontSize=15});texts.Children.Add(new TextBlock{Text=(data.ContainsKey("components")?A(data["components"]).Count():0)+" Komponenten · "+S(data,"state"),Foreground=muted,FontSize=11,Margin=new Thickness(0,7,0,0)});grid.Children.Add(texts);var button=new Button{Content="Zurücknehmen",IsEnabled=!busy&&S(data,"state")=="complete",Padding=new Thickness(16,9,16,9)};string captured=dir;button.Click+=delegate{StartEngine("Rollback",true,captured);};Grid.SetColumn(button,1);grid.Children.Add(button);card.Child=grid;panel.Children.Add(card);}catch{}}
 }
 void ShowLog(){var dialog=new Window{Title="BlackPink Studio · Protokoll",Owner=Window,Width=760,Height=440,Background=Brushes.Black,Foreground=accent,WindowStartupLocation=WindowStartupLocation.CenterOwner};dialog.Content=new TextBox{Text=String.Join(Environment.NewLine,logLines),IsReadOnly=true,TextWrapping=TextWrapping.Wrap,Background=Brushes.Black,Foreground=accent,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,FontFamily=new FontFamily("Consolas"),FontSize=11,Padding=new Thickness(20)};dialog.ShowDialog();}
}


