// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Code-generation CLI for `#fory.derive`, `#fory.struct`, and `#fory.union`.
async fn main {
  let args = @env.args()
  let rest = if args.length() > 1 { args[1:] } else { [] }
  @cli.run(@codegen.ForyGen::new(), rest.to_owned())
}
