# Dart ↔ C# Sözlüğü

Bu projede geçen her Dart yapısı burada. Kodda tanımadığın bir şey görünce önce buraya bak.
Her satırda: Dart yazımı, C#'taki karşılığı ve kısa açıklama var.

---

## 1. Değişkenler ve null

| Dart | C# | Açıklama |
|---|---|---|
| `var x = 5;` | `var x = 5;` | Aynı. Tür derleyici tarafından çıkarılır. |
| `final x = 5;` | `readonly` (alan) / tek atamalı yerel | **Bir kez** atanır, sonra değişmez. Dart'ta en çok bu kullanılır. |
| `const x = 5;` | `const int x = 5;` | Derleme anında bilinen sabit. `const` nesne bile olabilir: `const Duration(days: 7)`. |
| `String? name` | `string? name` | Null olabilir. `String` (soru işaretsiz) **asla** null olamaz, derleyici zorlar. |
| `name!` | `name!` | "Bu null değil, eminim" demek. Yanılırsan çalışma anında hata. |
| `name?.length` | `name?.Length` | `name` null ise sonuç null, değilse `length`. |
| `a ?? b` | `a ?? b` | `a` null ise `b`. |
| `late String x;` | (yok) | "Sonra atayacağım ama kullanmadan önce atanmış olacak." `api_test.dart`'ta `late Handler handler;`. |

> **Fark:** C#'ta `readonly` sadece sınıf alanına yazılır. Dart'ta `final` her yerde yazılır, yerel değişkende bile.
> Bu projede neredeyse her değişken `final`. `var` gördüğün yerde değer sonradan değişiyor demektir (ör. sayaçlar).

## 2. Sınıflar ve constructor

| Dart | C# karşılığı |
|---|---|
| `class A { A(this.x); final int x; }` | `class A { public A(int x) { X = x; } public int X { get; } }` |
| `A({required this.x})` | Named parameter: `new A(x: 5)`. Dart'ta `{}` içindeki parametreler **isimle** verilir. `required` zorunlu yapar. |
| `A({this.x = 3})` | Varsayılan değerli opsiyonel parametre: `A(int x = 3)` |
| `A._(this.x);` | `private A(int x)`: Alt çizgi = **private**. Bu, `LocalDate._(...)`'taki gizli constructor. |
| `A.fromJson(...)` | Named constructor. C#'ta yok; en yakını `static A FromJson(...)`. |
| `factory A.create(...) => A(...)` | `static A Create(...)`. Yeni nesne yerine hazır bir nesne de döndürebilir. |
| `: _utc = DateTime.utc(...)` | Initializer list: constructor gövdesinden **önce** alanı doldurur. C#'ta `: base(...)` yerine alan atama gibi düşün. |
| `const A(...)` | Değişmez nesne. Aynı değerli iki `const` nesne bellekte tek kopya olur. |
| `class B extends A` | `class B : A` |
| `required super.title` | `: base(title)` yazmanın kısa yolu. `Task` constructor'ında görürsün. |
| `implements Comparable<X>` | `: IComparable<X>` |
| `@override` | `override` anahtar kelimesi. Dart'ta isteğe bağlı bir işaret ama hep yazılır. |

### Gizlilik (private)

Dart'ta `private` / `public` kelimesi **yok**. İsim alt çizgiyle başlıyorsa (`_utc`, `_build`) o **dosya** dışından görünmez.
C#'taki `private`'tan farkı: sınıfa değil dosyaya (kütüphaneye) özel.

### Getter

```dart
int get year => _utc.year;
```

C#: `public int Year => _utc.Year;` (expression-bodied property). Birebir aynı fikir.

### `=>` ok sözdizimi

`int f(int a) => a * 2;` ≡ `int f(int a) { return a * 2; }`. C#'taki expression-bodied member ile aynı.

## 3. Özel sınıf türleri

| Dart | C# karşılığı | Projede |
|---|---|---|
| `abstract class` | `abstract class` | |
| `abstract interface class X` | `interface IX` | `TaskRepository`, `CalendarApi`. Sadece imza, gövde yok. |
| `abstract final class X { static const ... }` | `static class X { public const ... }` | `TaskStatus`, `Frequency`. Örneği oluşturulamayan sabit kutusu. |
| `sealed class X` | C# 9 `abstract record` + switch (tam karşılığı yok) | Mobilde `OccurrenceAction`. Alt türleri aynı dosyada, `switch` hepsini ele almak **zorunda**. |
| `enum Frequency { daily('daily'); ... }` | `enum` + değer alanı (C#'ta enum alan taşıyamaz) | Mobilde. Dart enum'u alan ve metot taşıyabilir. |

## 4. Koleksiyonlar

| Dart | C# |
|---|---|
| `List<int>` / `[1, 2]` | `List<int>` / `new() { 1, 2 }` |
| `Set<String>` / `{'a', 'b'}` | `HashSet<string>` |
| `Map<String, int>` / `{'a': 1}` | `Dictionary<string, int>` |
| `Map<String, Object?>` | `Dictionary<string, object?>`: JSON nesnesinin Dart'taki hâli |
| `list.where((x) => x > 1)` | `list.Where(x => x > 1)` (LINQ) |
| `list.map((x) => x * 2)` | `list.Select(x => x * 2)` |
| `list.any(...)` / `list.contains(x)` | `Any(...)` / `Contains(x)` |
| `.toList()` / `.toSet()` | `.ToList()` / `.ToHashSet()` |
| `map['key']` | `dict["key"]`, ama anahtar yoksa **null döner**, hata atmaz! |
| `map.containsKey('k')` | `ContainsKey("k")` |

### Koleksiyon içinde `if`, `for` ve `...` (C#'ta yok)

```dart
final json = {
  'id': id,
  ...super.toJson(),
  if (title != null) 'title': title,
  for (final e in exceptions) e.occurrenceDate: e,
};
```

- `...başkaMap` → **spread**: başka bir map'in/listenin tüm elemanlarını buraya dök.
- `if (koşul) 'k': v` → **collection-if**: koşul doğruysa elemanı ekle, değilse hiç ekleme.
- `for (...) k: v` → **collection-for**: döngüyle eleman üret. C#'taki `exceptions.ToDictionary(e => e.OccurrenceDate)` gibi.
- `[for (final t in tasks) if (t.recurrence != null) t.id]` → LINQ'te `tasks.Where(...).Select(t => t.Id).ToList()`.

`{...a, ...b}`: önce `a` dökülür, sonra `b`. Aynı anahtar varsa **sonraki kazanır**. `TaskService.update` bu kurala dayanır.

## 5. Tür kontrolü

| Dart | C# |
|---|---|
| `x is String` | `x is string` |
| `x is! String` | `x is not string` |
| `x as String` | `(string)x` (yanlışsa hata) |
| `if (x is String) { x.length }` | `if (x is string s) { s.Length }`: Dart'ta yeni değişken gerekmez, `x` bloğun içinde otomatik `String` olur (type promotion). |

## 6. Fonksiyonlar

| Dart | C# |
|---|---|
| `void f(int a, [int b = 0])` | `void F(int a, int b = 0)`: `[]` = konumlu opsiyonel |
| `void f({required int a})` | Named argüman zorunlu |
| `(x) => x * 2` | `x => x * 2` (lambda) |
| İç içe fonksiyon: `String two(int n) => ...;` | C# local function ile aynı |
| `Function` / `DateTime Function()` | `Func<DateTime>` |
| `typedef Handler = ...` | `delegate` / `using Handler = ...` |

## 7. async

| Dart | C# |
|---|---|
| `Future<int>` | `Task<int>` |
| `Future<void>` | `Task` |
| `async` / `await` | Aynı |
| `Future.wait([a, b])` | `Task.WhenAll(a, b)` |
| `Stream<T>` | `IAsyncEnumerable<T>` (bu projede neredeyse yok) |

> **Dikkat:** Projede `Task` diye bir **model sınıfımız** var (görev). C#'taki `Task` ile karışmasın; Dart'ta asenkron tür `Future`.

## 8. Generator: `sync*` ve `yield`

```dart
Iterable<int> sayilar() sync* {
  for (var i = 0; ; i++) {
    yield i;
  }
}
```

C#:

```csharp
IEnumerable<int> Sayilar() {
  for (var i = 0; ; i++) yield return i;
}
```

**Birebir aynı fikir.** Sonsuz döngü sorun değil, çünkü tüketen taraf `break` edene kadar sadece istenen kadar değer üretilir.
Tekrar motorunun (`RecurrenceEngine.startTimes`) kalbi bu.

## 9. switch

```dart
switch (rule.frequency) {
  case Frequency.daily:
    ...
  case Frequency.weekly:
    ...
}
```

C#'tan farkı: Dart'ta case'ler **otomatik düşmez**, `break` yazmak gerekmez.

Switch **ifadesi** (değer döndüren):

```dart
final unit = switch (frequency) {
  Frequency.daily => 'günde',
  Frequency.weekly => 'haftada',
  Frequency.monthly => 'ayda',
};
```

C# 8 switch expression ile neredeyse aynı yazım.

## 10. Record (demet)

```dart
(int, Object?) sonuc = (200, {'status': 'ok'});
final (status, body) = sonuc;
```

C#: `(int, object?) sonuc = (200, ...); var (status, body) = sonuc;`. **Aynı** (ValueTuple ve deconstruction).

## 11. Cascade `..`

```dart
final router = Router()
  ..get('/a', handlerA)
  ..post('/b', handlerB);
```

"Aynı nesne üzerinde art arda çağır, en sonda nesnenin kendisini döndür." C#'taki fluent API'ye benzer ama metotların `this` döndürmesi gerekmez.
Uzun hâli:

```dart
final router = Router();
router.get('/a', handlerA);
router.post('/b', handlerB);
```

## 12. String

| Dart | C# |
|---|---|
| `'Merhaba $ad'` | `$"Merhaba {ad}"` |
| `'Toplam ${a + b}'` | `$"Toplam {a + b}"` |
| `r'^\d{4}$'` | `@"^\d{4}$"` (raw: ters bölü kaçmaz) |
| `'''çok satırlı'''` | `"""çok satırlı"""` (C# 11) |
| Yan yana iki string: `'abc' 'def'` | Otomatik birleşir → `'abcdef'` |

## 13. import

| Dart | C# |
|---|---|
| `import 'package:shelf/shelf.dart';` | `using Shelf;` (NuGet paketi) |
| `import '../models/task.dart';` | Aynı projedeki başka dosya |
| `import '...' as tz;` | `using tz = ...;`: sonra `tz.getLocation(...)` yazılır |
| `export 'src/...';` | Başka dosyanın içeriğini dışarı açar. `takvim_server.dart` buna "barrel" der. |

`pubspec.yaml` ≈ `.csproj` + NuGet referansları. `dart pub get` ≈ `dotnet restore`. `dart test` ≈ `dotnet test`.
