//// The title screen: block letters on a field of stars.

import etui/buffer.{type Buffer}
import etui/geometry.{Position}
import etui/style.{type Color, Rgb}
import gleam/int
import gleam/list
import gleam/string

const words = ["SPACE", "DUEL"]

const subtitle = "an FTL-like experience"

/// A 5 × 7 letter, `#` for a pixel.
fn glyph(letter: String) -> List(String) {
  case letter {
    "S" -> [".####", "#....", "#....", ".###.", "....#", "....#", "####."]
    "P" -> ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."]
    "A" -> [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"]
    "C" -> [".####", "#....", "#....", "#....", "#....", "#....", ".####"]
    "E" -> ["#####", "#....", "#....", "####.", "#....", "#....", "#####"]
    "D" -> ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."]
    "U" -> ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."]
    "L" -> ["#....", "#....", "#....", "#....", "#....", "#....", "#####"]
    _ -> []
  }
}

/// Cells of a word: each pixel is two cells wide, letters one pixel apart.
fn cells(word: String) -> List(#(Int, Int)) {
  string.to_graphemes(word)
  |> list.index_map(fn(letter, i) {
    glyph(letter)
    |> list.index_map(fn(row, y) {
      string.to_graphemes(row)
      |> list.index_map(fn(p, x) { #(p, x) })
      |> list.filter_map(fn(pair) {
        case pair.0 {
          "#" -> Ok(#({ i * 6 + pair.1 } * 2, y))
          _ -> Error(Nil)
        }
      })
    })
    |> list.flatten
  })
  |> list.flatten
}

fn word_width(word: String) -> Int {
  string.length(word) * 12 - 2
}

fn put(buf: Buffer, x: Int, y: Int, s: String, fg: Color) -> Buffer {
  buffer.set_string(
    buf,
    Position(x, y),
    s,
    style.default_style() |> style.with_fg(fg),
  )
}

/// Draw the title screen over `width` × `height` cells at time `t`, in ms.
pub fn draw(buf: Buffer, width: Int, height: Int, t: Int) -> Buffer {
  let buf = stars(buf, width, height, t)
  let top = int.max({ height - 21 } / 2, 0)
  let buf =
    list.index_fold(words, buf, fn(buf, word, i) {
      let x0 = { width - word_width(word) } / 2
      let y0 = top + i * 9
      let pixels = cells(word)
      // Shadow first, one cell down and right, then the letters.
      let buf =
        list.fold(pixels, buf, fn(buf, c) {
          put(buf, x0 + c.0 + 1, y0 + c.1 + 1, "██", Rgb(24, 40, 90))
        })
      list.fold(pixels, buf, fn(buf, c) {
        put(buf, x0 + c.0, y0 + c.1, "██", gradient(c.1))
      })
    })
  let y = top + 18
  let buf =
    put(
      buf,
      { width - string.length(subtitle) } / 2,
      y,
      subtitle,
      Rgb(170, 180, 205),
    )
  case t / 600 % 2 {
    0 -> put(buf, { width - 11 } / 2, y + 3, "press space", Rgb(255, 214, 90))
    _ -> buf
  }
}

/// Top rows light cyan, bottom rows deep blue.
fn gradient(row: Int) -> Color {
  Rgb(120 - row * 12, 230 - row * 14, 255)
}

/// A sparse field of stars, some of them twinkling.
fn stars(buf: Buffer, width: Int, height: Int, t: Int) -> Buffer {
  use buf, y <- int.range(0, height, buf)
  use buf, x <- int.range(0, width, buf)
  let n = { x * 73 + y * 151 + x * y * 7 } % 97
  case n {
    0 -> put(buf, x, y, "·", Rgb(90, 96, 120))
    1 ->
      case { t / 300 + x } % 4 {
        0 -> put(buf, x, y, "✦", Rgb(230, 235, 255))
        _ -> put(buf, x, y, "·", Rgb(150, 160, 190))
      }
    _ -> buf
  }
}
