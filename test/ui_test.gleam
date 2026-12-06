import etui/backend.{Resize}
import etui/buffer
import etui/geometry
import gleam/list
import spaceduel/game
import spaceduel/ui

// Every size draws a full buffer, from far too small to roomy, so a layout
// change cannot crash the game on someone's terminal.
pub fn any_size_draws_test() {
  list.each([#(20, 5), #(91, 25), #(92, 26), #(120, 40), #(200, 60)], fn(size) {
    let #(w, h) = size
    let g = game.new(9, 0) |> game.update(Resize(w, h), 0)
    let g = game.update(g, backend.Tick, 30_000)
    let screen = geometry.rect_new(0, 0, w, h)
    let buf = ui.view(g, screen)
    assert buffer.width(buf) == w
    assert buffer.height(buf) == h
  })
}
