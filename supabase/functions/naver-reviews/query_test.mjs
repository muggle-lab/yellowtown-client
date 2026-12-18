import assert from "node:assert/strict";
import { searchQuery } from "./query.ts";

const school = { name: "하늘유치원", address: "경기도 안양시 동안구 시민대로 1" };
assert.equal(searchQuery(school, []), '"하늘유치원"');
assert.equal(searchQuery(school, [{address: "경기도 성남시 분당구"}]), '안양시 "하늘유치원"');
assert.equal(searchQuery(school, [{address: "경기도 안양시 만안구"}]), '안양시 동안구 "하늘유치원"');
