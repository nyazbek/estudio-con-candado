using System;using System.IO;using System.Linq;
class F{static void Main(string[] a){string d=AppDomain.CurrentDomain.BaseDirectory,f=d+"on.txt",c=d+"creado.txt";bool on=File.Exists(f);
Console.WriteLine();if(a[0]!="-status")File.AppendAllText(d+"log.txt",string.Join("|",a)+"\n");
bool existe=!a[1].StartsWith("Estudio: ")||(File.Exists(c)&&File.ReadAllLines(c).Contains(a[1]));
if(a[0]=="-add-block"){if(existe)Console.WriteLine("Error: Invalid block name. This block name is already used.");else File.AppendAllText(c,a[1]+"\n");return;}
if(!existe){Console.WriteLine("Error: Invalid block name. Note that block names are case-sensitive.");return;}
if(a[0]=="-add"){string k=string.Join("|",a);if(File.ReadAllLines(d+"log.txt").Count(x=>x==k)>1)Console.WriteLine("Error: This exception is invalid or was already added.");return;}
if(a[0]=="-status"){Console.WriteLine(on?"Enabled":"Disabled");return;}
if(File.Exists(d+"falla.txt")){Console.WriteLine("Error: falla simulada.");return;}
if(a[0]=="-start"&&!on)File.WriteAllText(f,a[3]);
if(a[0]=="-stop"&&on){if(File.ReadAllText(f)==a[3])File.Delete(f);else Console.WriteLine("Error: Invalid password provided.");}}}
