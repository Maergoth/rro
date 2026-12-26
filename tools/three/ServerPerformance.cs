using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Linq;
using System.Windows.Forms;
using System.Web.Script.Serialization;

namespace RushRevenueLauncher
{
    sealed class ServerPerformance : Control
    {
        sealed class Sample
        {
            public DateTime At;
            public double Cpu, Ram, Tick, Worst, Upload, Players, Venues, Guests;
        }
        readonly Color background=Color.FromArgb(24,48,63), card=Color.FromArgb(15,35,48), white=Color.WhiteSmoke, muted=Color.FromArgb(160,181,193), green=Color.FromArgb(120,201,171), amber=Color.FromArgb(244,188,93), red=Color.FromArgb(239,118,110), blue=Color.FromArgb(119,183,241);
        readonly List<Sample> history=new List<Sample>();
        string lastFile=""; DateTime lastWrite; DateTime processStarted;
        bool running;
        public string Summary { get; private set; }
        internal object[] RemoteSamples() {
            return history.Skip(Math.Max(0,history.Count-60)).Select(s=>(object)new {
                at=s.At.ToString("o"),cpu=s.Cpu,ram=s.Ram,tick=s.Tick,worst=s.Worst,
                upload=s.Upload,players=s.Players,venues=s.Venues,guests=s.Guests
            }).ToArray();
        }
        public ServerPerformance() { DoubleBuffered=true; BackColor=background; Summary="Waiting for performance data…"; }
        static double Number(Dictionary<string,object> row,string key) {
            object value; if(row==null||!row.TryGetValue(key,out value)||value==null)return 0;
            try { return Convert.ToDouble(value); } catch{return 0;}
        }
        static Dictionary<string,object> Object(Dictionary<string,object> row,string key) {
            object value; return row!=null&&row.TryGetValue(key,out value)?value as Dictionary<string,object>:null;
        }
        static IEnumerable<Sample> Read(string file)
        {
            if(!File.Exists(file))yield break;
            string text;
            using(var stream=new FileStream(file,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)) {
                long offset=Math.Max(0,stream.Length-512*1024);stream.Seek(offset,SeekOrigin.Begin);
                using(var reader=new StreamReader(stream)){if(offset>0)reader.ReadLine();text=reader.ReadToEnd();}
            }
            var json=new JavaScriptSerializer();
            foreach(string line in text.Split('\n')) {
                Sample sample=null;
                try {
                    var report=json.Deserialize<Dictionary<string,object>>(line);
                    DateTime at;
                    if(report==null||!report.ContainsKey("at")||!DateTime.TryParse(Convert.ToString(report["at"]),out at))continue;
                    var tick=Object(report,"tick"); var inputs=Object(report,"inputBatchMs"); var publication=Object(report,"publication");
                    double worst=new[]{Number(report,"loopMaxMs"),Number(tick,"maxMs"),Number(inputs,"maxMs"),Number(Object(publication,"capture"),"maxMs"),Number(Object(publication,"slice"),"maxMs"),Number(Object(publication,"looks"),"maxMs"),Number(Object(publication,"admission"),"maxMs")}.Max();
                    sample=new Sample{At=at.ToUniversalTime(),Cpu=Number(report,"cpuCorePct"),Ram=Number(report,"rssMiB"),Tick=Number(tick,"p95Ms"),Worst=worst,Upload=Number(report,"outKBps"),Players=Number(report,"recentPlayers"),Venues=Number(report,"venues"),Guests=Number(report,"guests")};
                } catch { }
                if(sample!=null)yield return sample;
            }
        }
        public void RefreshSamples(string build,bool online)
        {
            running=online;
            if(!online){Summary="World offline  ·  Performance history is paused";Invalidate();return;}
            string file=Path.Combine(build,"logs/server-capacity.jsonl");
            try {
                int pid=Int32.Parse(File.ReadAllText(Path.Combine(build,"run/rro-server.pid")).Trim());
                DateTime start; using(var process=System.Diagnostics.Process.GetProcessById(pid))start=process.StartTime.ToUniversalTime();
                DateTime stamp=File.GetLastWriteTimeUtc(file);
                if(file!=lastFile||stamp!=lastWrite||start!=processStarted){
                    var samples=Read(file).Where(s=>s.At>=start&&s.At>=DateTime.UtcNow.AddMinutes(-30)).OrderBy(s=>s.At).ToList();
                    history.Clear();history.AddRange(samples);lastFile=file;lastWrite=stamp;processStarted=start;
                }
            } catch(IOException){} catch(UnauthorizedAccessException){} catch(ArgumentException){} catch(InvalidOperationException){}
            var latest=history.LastOrDefault();
            if(latest==null){Summary="World online  ·  First performance sample arrives within 30 seconds";}
            else if((DateTime.UtcNow-latest.At).TotalSeconds>90)Summary="Performance readings delayed  ·  Last sample was "+Age(latest)+" ago";
            else Summary=String.Format("{0}  ·  {1:0} players  ·  Worst recent stall {2:0} ms  ·  Updated {3} ago",latest.Worst>=100?"Performance needs attention":latest.Worst>=40?"Occasional slowdown":"World running smoothly",latest.Players,latest.Worst,Age(latest));
            Invalidate();
        }
        static string Age(Sample s){return Math.Max(0,(DateTime.UtcNow-s.At).TotalSeconds).ToString("0")+"s";}
        static string Memory(double mib){return mib>=1024?(mib/1024).ToString("0.0")+" GB":mib.ToString("0")+" MB";}
        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e); var g=e.Graphics;g.SmoothingMode=SmoothingMode.AntiAlias;g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            float w=ClientSize.Width,h=ClientSize.Height;
            g.Clear(background);
            if(w<350||h<220)return;
            var sample=history.LastOrDefault();
            using(var title=new Font("Segoe UI",12f,FontStyle.Bold))using(var small=new Font("Segoe UI",9f))using(var big=new Font("Segoe UI",22f,FontStyle.Bold)) {
                float gap=10,margin=12,cw=(w-2*margin-3*gap)/4;
                var rects=Enumerable.Range(0,4).Select(i=>new RectangleF(margin+i*(cw+gap),12,cw,93)).ToArray();
                bool current=running&&sample!=null&&(DateTime.UtcNow-sample.At).TotalSeconds<=90;
                string dash="—";
                Card(g,rects[0],"PLAYERS",current?sample.Players.ToString("0"):dash,current?String.Format("{0:0} venues · {1:0} guests",sample.Venues,sample.Guests):"Awaiting live data",white,title,small,big);
                Card(g,rects[1],"SERVER CPU",current?(sample.Cpu/Math.Max(1,Environment.ProcessorCount)).ToString("0.0")+"%":dash,current?sample.Cpu.ToString("0")+"% of one logical core":"Share of this computer",white,title,small,big);
                Card(g,rects[2],"SERVER MEMORY",current?Memory(sample.Ram):dash,current?"Resident memory":"RAM used by the world",white,title,small,big);
                Card(g,rects[3],"WORST STALL",current?sample.Worst.ToString("0")+" ms":dash,current?(sample.Worst<40?"Within 40 ms target":sample.Worst<100?"Above 40 ms target":"Significant slowdown"):"Target under 40 ms",current?(sample.Worst<40?green:sample.Worst<100?amber:red):white,title,small,big);
                float chartTop=117,chartHeight=Math.Max(100,h-chartTop-35),leftWidth=(w-2*margin-gap)*.60f;
                Chart(g,new RectangleF(margin,chartTop,leftWidth,chartHeight),"Response time",history,s=>s.Worst,s=>s.Tick,40,"ms",green,amber,title,small);
                Chart(g,new RectangleF(margin+leftWidth+gap,chartTop,w-2*margin-gap-leftWidth,chartHeight),"Server CPU over time",history,s=>s.Cpu,null,100,"%",blue,amber,title,small);
                DrawText(g,current?String.Format("Last sample {0} ago  ·  Network out {1:0} KB/s  ·  Charts show up to 30 minutes",Age(sample),sample.Upload):"Samples are collected every 30 seconds while the world is online.",small,muted,new RectangleF(margin,h-26,w-2*margin,20));
            }
        }
        void DrawText(Graphics g,string value,Font font,Color color,RectangleF rect){using(var brush=new SolidBrush(color))g.DrawString(value,font,brush,rect);}
        void Card(Graphics g,RectangleF r,string label,string value,string detail,Color valueColor,Font title,Font small,Font large) {
            using(var brush=new SolidBrush(card))g.FillRectangle(brush,r);
            DrawText(g,label,small,muted,new RectangleF(r.X+10,r.Y+9,r.Width-20,18));
            DrawText(g,value,large,valueColor,new RectangleF(r.X+8,r.Y+28,r.Width-16,40));
            DrawText(g,detail,small,muted,new RectangleF(r.X+10,r.Y+69,r.Width-20,22));
        }
        void Chart(Graphics g,RectangleF r,string label,List<Sample> rows,Func<Sample,double> primary,Func<Sample,double> secondary,double target,string unit,Color line,Color second,Font title,Font small) {
            using(var brush=new SolidBrush(card))g.FillRectangle(brush,r);
            DrawText(g,label,title,white,new RectangleF(r.X+10,r.Y+8,r.Width-20,24));
            var plot=new RectangleF(r.X+48,r.Y+39,r.Width-63,r.Height-80);
            if(plot.Width<10||plot.Height<10)return;
            double peak=rows.Count==0?0:rows.Max(s=>Math.Max(primary(s),secondary==null?0:secondary(s)));
            double max=Math.Max(target*1.25,Math.Ceiling(peak/target)*target);
            if(max<=0)max=target;
            using(var grid=new Pen(Color.FromArgb(45,73,90)))using(var dash=new Pen(amber){DashStyle=DashStyle.Dash}) {
                for(int i=0;i<=3;i++){float y=plot.Bottom-plot.Height*i/3;g.DrawLine(grid,plot.Left,y,plot.Right,y);DrawText(g,(max*i/3).ToString("0")+unit,small,muted,new RectangleF(r.X+4,y-9,44,20));}
                float threshold=plot.Bottom-(float)(target/max)*plot.Height;g.DrawLine(dash,plot.Left,threshold,plot.Right,threshold);
            }
            if(rows.Count>0){
                DateTime end=rows.Last().At,begin=end.AddMinutes(-30);
                var points=rows.Select(s=>new PointF(plot.Left+Math.Max(0,(float)((s.At-begin).TotalMinutes/30))*plot.Width,plot.Bottom-(float)(primary(s)/max)*plot.Height)).ToArray();
                DrawLine(g,points,line);
                if(secondary!=null)DrawLine(g,rows.Select(s=>new PointF(plot.Left+Math.Max(0,(float)((s.At-begin).TotalMinutes/30))*plot.Width,plot.Bottom-(float)(secondary(s)/max)*plot.Height)).ToArray(),blue);
            } else DrawText(g,"Waiting for samples",small,muted,new RectangleF(plot.X+10,plot.Y+10,plot.Width-20,25));
            if(secondary!=null){
                DrawText(g,"● Worst stall",small,line,new RectangleF(r.X+10,r.Bottom-31,110,24));
                DrawText(g,"● Tick p95",small,blue,new RectangleF(r.X+126,r.Bottom-31,100,24));
                DrawText(g,"– 40 ms target",small,amber,new RectangleF(r.X+232,r.Bottom-31,140,24));
            } else DrawText(g,"One logical core = 100%",small,muted,new RectangleF(r.X+10,r.Bottom-31,r.Width-20,24));
        }
        static void DrawLine(Graphics g,PointF[] points,Color color) {
            if(points.Length>1)using(var pen=new Pen(color,2.3f))g.DrawLines(pen,points);
            if(points.Length>0)using(var brush=new SolidBrush(color))g.FillEllipse(brush,points.Last().X-3,points.Last().Y-3,6,6);
        }
    }
}
