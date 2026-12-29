// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "error_class maps TooLarge and TooDeep to Exceeded" {
  let e1 = @moonfory.Refused::TooLarge(at=0, limit=10L, got=20L)
  let e2 = @moonfory.Refused::TooDeep(at=2, limit=5)
  let e3 = @moonfory.Refused::Truncated(at=1, want=4, got=2)
  let e4 = @moonfory.Refused::Cyclic(at=3, got=0)
  assert_eq(e1.error_class(), @moonward.ErrorClass::Exceeded)
  assert_eq(e2.error_class(), @moonward.ErrorClass::Exceeded)
  assert_eq(e3.error_class(), @moonward.ErrorClass::Refused)
  assert_eq(e4.error_class(), @moonward.ErrorClass::Refused)
}

///|
test "writer uses Latin1 compact string header for ASCII and UTF-8 otherwise" {
  let w = @moonfory.Writer::new()
  w.write_string("hello")
  let b = w.bytes()
  // (5 << 2) | 0 = 20 = 0x14 (Latin1 header) + 5 bytes
  assert_eq(b.length(), 6)
  assert_eq(b.at(0).to_int(), 0x14)
  let r = @moonfory.Reader::new(b[:])
  assert_eq(r.read_string(), "hello")

  let w2 = @moonfory.Writer::new()
  w2.write_string("世界")
  let b2 = w2.bytes()
  assert_eq(b2.at(0).to_int() & 3, 2)
  let r2 = @moonfory.Reader::new(b2[:])
  assert_eq(r2.read_string(), "世界")
}

///|
test "meta string 5/6-bit compression roundtrip and table dedup" {
  for
    s in [
      "user_service", "com.example.order_item", "OrderItem", "HTTPServerV2", "中文_type",
      "",
    ] {
    let ms = @moonfory.MetaString::encode(s)
    let w = @moonfory.Writer::new()
    w.write_meta_string(ms)
    let r = @moonfory.Reader::new(w.bytes()[:])
    let got = r.read_meta_string()
    assert_eq(got.text, s)
    assert_eq(got.encoding, ms.encoding)
  }
  let ms_snake = @moonfory.MetaString::encode("order_line_item_detail")
  assert_eq(ms_snake.encoding, @moonfory.MetaEncoding::LowerSpecial)
  assert_true(ms_snake.data.length() < "order_line_item_detail".length())

  let wt = @moonfory.MetaStringTable::new()
  let w = @moonfory.Writer::new()
  wt.write(w, "pkg.alpha")
  wt.write(w, "pkg.beta")
  wt.write(w, "pkg.alpha")
  assert_eq(wt.length(), 2)
  let rt = @moonfory.MetaStringTable::new()
  let r = @moonfory.Reader::new(w.bytes()[:])
  assert_eq(rt.read(r), "pkg.alpha")
  assert_eq(rt.read(r), "pkg.beta")
  assert_eq(rt.read(r), "pkg.alpha")
  assert_true(r.is_done())
}

///|
test "type resolver numeric and named lookup plus MetaContext evolution" {
  let v1 = @moonfory.StructMeta::new("Item", 10, [
    @moonfory.FieldMeta::new("id", @moonfory.TypeId::Int32),
    @moonfory.FieldMeta::new("name", @moonfory.TypeId::String),
    @moonfory.FieldMeta::new("old_flag", @moonfory.TypeId::Bool),
  ])
  let v2 = @moonfory.StructMeta::new("Item", 10, [
    @moonfory.FieldMeta::new("name", @moonfory.TypeId::String),
    @moonfory.FieldMeta::new("id", @moonfory.TypeId::Int32),
    @moonfory.FieldMeta::new("extra", @moonfory.TypeId::Float64, nullable=true),
  ])
  let res = @moonfory.TypeResolver::new()
  res.register_struct(v1, ns="acme")
  assert_eq(res.struct_by_id(10), Some(v1))
  assert_eq(res.struct_by_name("acme", "Item"), Some(v1))
  let um = @moonfory.UnionMeta::new(
    20,
    "Shape",
    [(0, "Circle", Float64), (1, "Label", String)],
    ns="geom",
  )
  res.register_union(um)
  assert_eq(res.union_by_id(20), Some(um))
  assert_eq(res.union_by_name("geom", "Shape"), Some(um))
  assert_eq(um.find_tag(1), Some(("Label", @moonfory.TypeId::String)))

  let (pairs, missing) = @moonfory.match_schemas(v1, v2)
  assert_eq(pairs.length(), 3)
  assert_eq(missing.length(), 1)
  assert_eq(missing[0], 2)

  let wctx = @moonfory.MetaContext::new()
  let w = @moonfory.Writer::new()
  wctx.write_meta(w, v1)
  wctx.write_meta(w, v1)
  assert_eq(wctx.length(), 1)
  let rctx = @moonfory.MetaContext::new()
  let r = @moonfory.Reader::new(w.bytes()[:])
  let got1 = rctx.read_meta(r)
  let got2 = rctx.read_meta(r)
  assert_eq(got1.name(), "Item")
  assert_eq(got2.name(), "Item")
  assert_eq(got1.hash(), v1.hash())
  assert_true(r.is_done())
}

///|
test "extended codecs: Option, FixedArray, Set, BigInt, Uuid" {
  let opt_some : Int32? = Some(42)
  let opt_none : Int32? = None
  let b1 = @moonfory.dumps(opt_some)
  let b2 = @moonfory.dumps(opt_none)
  assert_eq((@moonfory.loads(b1) : Int32?), Some(42))
  assert_eq((@moonfory.loads(b2) : Int32?), None)

  let fixed : FixedArray[Int32] = [1, 2, 3]
  let bf = @moonfory.dumps(fixed)
  assert_eq((@moonfory.loads(bf) : FixedArray[Int32]), [1, 2, 3])

  let s : Set[String] = Set::from_array(["a", "b"])
  let bs = @moonfory.dumps(s)
  let rs : Set[String] = @moonfory.loads(bs)
  assert_eq(rs.length(), 2)
  assert_true(rs.contains("a"))
  assert_true(rs.contains("b"))

  let big = 123456789012345678901234567890N
  let bb = @moonfory.dumps(big)
  assert_eq((@moonfory.loads(bb) : @bigint.BigInt), big)

  let id = @moonuuid.parse("550e8400-e29b-41d4-a716-446655440000")
  let bu = @moonfory.dumps(id)
  assert_eq((@moonfory.loads(bu) : @moonuuid.Uuid), id)
}

///|
test "dense primitive arrays via PodView and zero-copy RowWriter/RowCursor" {
  let w = @moonfory.Writer::new()
  let floats : Array[Float] = [1.5, -2.5, 3.25]
  @moonfory.write_f32_array(w, floats[:])
  let r = @moonfory.Reader::new(w.bytes()[:])
  assert_eq(r.read_type_id(), @moonfory.TypeId::Float32Array)
  let pod = @moonfory.read_f32_pod(r)
  assert_eq(pod.length(), 3)
  assert_eq(pod.get_f32_le(0), (1.5 : Float))
  assert_eq(pod.get_f32_le(1), (-2.5 : Float))
  assert_eq(pod.get_f32_le(2), (3.25 : Float))

  let schema = @moonfory.RowSchema::new([
    { name: "id", ty: Int64, nullable: false, },
    { name: "score", ty: Float64, nullable: false, },
    { name: "tag", ty: String, nullable: true, },
    { name: "ok", ty: Bool, nullable: false, },
  ])
  let buf = @slice.MutByteSlice::alloc(128)
  let rw = @moonfory.RowWriter::new(buf, schema)
  rw.set_i64(0, 99L)
  rw.set_f64(1, 3.14)
  rw.set_str(2, "fast")
  rw.set_bool(3, true)
  let raw = rw.finish()
  let cur = @moonfory.RowCursor::new(raw[:], schema)
  assert_eq(cur.get_i64(0), 99L)
  assert_eq(cur.get_f64(1), 3.14)
  assert_eq(cur.get_str_view(2).to_owned(), "fast")
  assert_eq(cur.get_bool(3), true)
  assert_eq(cur[0], @moonfory.RowValue::Int64(99L))
}

///|
test "Value index operator and codegen emit_all produce valid Codec code" {
  let meta = @moonfory.StructMeta::new("Point", 7, [
    @moonfory.FieldMeta::new("x", @moonfory.TypeId::Int32),
    @moonfory.FieldMeta::new("y", @moonfory.TypeId::Int32),
  ])
  let v = @moonfory.Value::Struct(meta, [
    ("x", @moonfory.Value::Int(3L)),
    ("y", @moonfory.Value::Int(4L)),
  ])
  assert_eq(v["x"], @moonfory.Value::Int(3L))
  assert_eq(v["missing"], @moonfory.Value::Null)

  let src =
    #|#fory.struct(id="7")
    #|pub struct Point {
    #|  x : Int32
    #|  y : Int32
    #|}
  let decls = @gen.read("point.mbt", src)
  let specs = @codegen.collect_specs(decls)
  assert_eq(specs.length(), 1)
  let emitted = @codegen.emit_all(specs)
  assert_true(emitted.contains("pub impl @moonfory.Codec for Point"))
  assert_true(emitted.contains("w.write_var_u32(7U)"))
  let h = meta.hash().to_string()
  assert_true(emitted.contains("w.write_i32(\{h})"))
}

///|
test "unused imports guard" {
  let _ = @utf8.encode("")
  let _ = @base16.encode(b"")
  let _ = @moondate.Date::of_days(0)
  let _ = @moonknob.Wins::Extra
  let _ = @moonmodel.Model::new("m", [])
  assert_true(true)
}
