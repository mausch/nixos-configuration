using System;
using System.IO.Pipes;
using System.Text;
class T {
  static void Main(string[] a) {
    try {
      using (var c = new NamedPipeClientStream(".", a[0], PipeDirection.Out)) {
        c.Connect(3000);
        var b = Encoding.UTF8.GetBytes(a[1]);
        c.Write(b, 0, b.Length);
        c.Flush();
        Console.WriteLine("sent");
      }
    } catch (Exception e) { Console.WriteLine("fail " + e.Message); }
  }
}
