#pragma once

#include "../include/gdextension_interface.h"

#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

namespace msim {

// Exact ABI storage sizes verified against Godot 4.5.1 win64 extension_api.json (float_64 config)
constexpr size_t SZ_VARIANT = 24;
constexpr size_t SZ_STRING = 8;
constexpr size_t SZ_STRING_NAME = 8;
constexpr size_t SZ_DICT = 8;
constexpr size_t SZ_ARRAY = 8;
constexpr size_t SZ_PACKED_I32 = 16;
constexpr size_t SZ_PACKED_F64 = 16;
constexpr size_t SZ_PACKED_V2 = 16;
constexpr size_t SZ_PACKED_STR = 16;

constexpr GDExtensionInt HASH_PACKED_SIZE = 3173160232LL;
constexpr GDExtensionInt HASH_PACKED_RESIZE = 848867239LL;

struct alignas(8) RawVariant { uint8_t data[SZ_VARIANT]; };
struct alignas(8) RawString { uint8_t data[SZ_STRING]; };
struct alignas(8) RawStringName { uint8_t data[SZ_STRING_NAME]; };
struct alignas(8) RawDict { uint8_t data[SZ_DICT]; };
struct alignas(8) RawPackedI32 { uint8_t data[SZ_PACKED_I32]; };
struct alignas(8) RawPackedF64 { uint8_t data[SZ_PACKED_F64]; };
struct alignas(8) RawPackedV2 { uint8_t data[SZ_PACKED_V2]; };

struct Vector2f {
    float x;
    float y;
};
static_assert(sizeof(Vector2f) == 8, "Vector2 size must be 8 bytes in single-precision Godot 4.5");

struct Api {
    GDExtensionClassLibraryPtr library = nullptr;

    GDExtensionInterfaceVariantNewCopy variant_new_copy = nullptr;
    GDExtensionInterfaceVariantNewNil variant_new_nil = nullptr;
    GDExtensionInterfaceVariantDestroy variant_destroy = nullptr;
    GDExtensionInterfaceVariantGetType variant_get_type = nullptr;
    GDExtensionInterfaceVariantGetPtrConstructor variant_get_ptr_constructor = nullptr;
    GDExtensionInterfaceVariantGetPtrDestructor variant_get_ptr_destructor = nullptr;
    GDExtensionInterfaceVariantGetPtrBuiltinMethod variant_get_ptr_builtin_method = nullptr;
    GDExtensionInterfaceGetVariantFromTypeConstructor get_variant_from_type = nullptr;
    GDExtensionInterfaceGetVariantToTypeConstructor get_variant_to_type = nullptr;

    GDExtensionInterfaceStringNewWithUtf8Chars string_new_utf8 = nullptr;
    GDExtensionInterfaceStringNameNewWithUtf8Chars string_name_new_utf8 = nullptr;
    GDExtensionInterfaceStringToUtf8Chars string_to_utf8 = nullptr;

    GDExtensionInterfacePackedInt32ArrayOperatorIndex packed_i32_idx = nullptr;
    GDExtensionInterfacePackedInt32ArrayOperatorIndexConst packed_i32_cidx = nullptr;
    GDExtensionInterfacePackedFloat64ArrayOperatorIndex packed_f64_idx = nullptr;
    GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst packed_f64_cidx = nullptr;
    GDExtensionInterfacePackedVector2ArrayOperatorIndex packed_v2_idx = nullptr;
    GDExtensionInterfacePackedVector2ArrayOperatorIndexConst packed_v2_cidx = nullptr;

    GDExtensionInterfaceDictionaryOperatorIndex dict_idx = nullptr;
    GDExtensionInterfaceDictionaryOperatorIndexConst dict_cidx = nullptr;

    GDExtensionInterfaceClassdbRegisterExtensionClass5 classdb_register_class5 = nullptr;
    GDExtensionInterfaceClassdbRegisterExtensionClassMethod classdb_register_method = nullptr;
    GDExtensionInterfaceClassdbConstructObject2 classdb_construct_object2 = nullptr;
    GDExtensionInterfaceClassdbGetMethodBind classdb_get_method_bind = nullptr;
    GDExtensionInterfaceObjectMethodBindPtrcall object_method_bind_ptrcall = nullptr;
    GDExtensionInterfaceObjectSetInstance object_set_instance = nullptr;
    GDExtensionMethodBindPtr mb_obj_notification = nullptr;

    // Cached constructors/destructors/methods
    GDExtensionPtrConstructor ctor_dict = nullptr;
    GDExtensionPtrDestructor dtor_dict = nullptr;
    GDExtensionPtrConstructor ctor_i32 = nullptr;
    GDExtensionPtrDestructor dtor_i32 = nullptr;
    GDExtensionPtrConstructor ctor_f64 = nullptr;
    GDExtensionPtrDestructor dtor_f64 = nullptr;
    GDExtensionPtrConstructor ctor_v2 = nullptr;
    GDExtensionPtrDestructor dtor_v2 = nullptr;
    GDExtensionPtrDestructor dtor_str = nullptr;
    GDExtensionPtrDestructor dtor_sn = nullptr;

    GDExtensionPtrBuiltInMethod i32_size = nullptr;
    GDExtensionPtrBuiltInMethod i32_resize = nullptr;
    GDExtensionPtrBuiltInMethod f64_size = nullptr;
    GDExtensionPtrBuiltInMethod f64_resize = nullptr;
    GDExtensionPtrBuiltInMethod v2_size = nullptr;
    GDExtensionPtrBuiltInMethod v2_resize = nullptr;

    GDExtensionVariantFromTypeConstructorFunc var_from_bool = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_int = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_float = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_str = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_dict = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_i32 = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_f64 = nullptr;
    GDExtensionVariantFromTypeConstructorFunc var_from_v2 = nullptr;

    GDExtensionTypeFromVariantConstructorFunc var_to_bool = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_int = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_float = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_dict = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_i32 = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_f64 = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_v2 = nullptr;
    GDExtensionTypeFromVariantConstructorFunc var_to_vec2 = nullptr;

    bool init(GDExtensionInterfaceGetProcAddress get_proc, GDExtensionClassLibraryPtr lib) {
        library = lib;
        auto load = [&](const char *name) { return get_proc(name); };

        variant_new_copy = (GDExtensionInterfaceVariantNewCopy)load("variant_new_copy");
        variant_new_nil = (GDExtensionInterfaceVariantNewNil)load("variant_new_nil");
        variant_destroy = (GDExtensionInterfaceVariantDestroy)load("variant_destroy");
        variant_get_type = (GDExtensionInterfaceVariantGetType)load("variant_get_type");
        variant_get_ptr_constructor = (GDExtensionInterfaceVariantGetPtrConstructor)load("variant_get_ptr_constructor");
        variant_get_ptr_destructor = (GDExtensionInterfaceVariantGetPtrDestructor)load("variant_get_ptr_destructor");
        variant_get_ptr_builtin_method = (GDExtensionInterfaceVariantGetPtrBuiltinMethod)load("variant_get_ptr_builtin_method");
        get_variant_from_type = (GDExtensionInterfaceGetVariantFromTypeConstructor)load("get_variant_from_type_constructor");
        get_variant_to_type = (GDExtensionInterfaceGetVariantToTypeConstructor)load("get_variant_to_type_constructor");

        string_new_utf8 = (GDExtensionInterfaceStringNewWithUtf8Chars)load("string_new_with_utf8_chars");
        string_name_new_utf8 = (GDExtensionInterfaceStringNameNewWithUtf8Chars)load("string_name_new_with_utf8_chars");
        string_to_utf8 = (GDExtensionInterfaceStringToUtf8Chars)load("string_to_utf8_chars");

        packed_i32_idx = (GDExtensionInterfacePackedInt32ArrayOperatorIndex)load("packed_int32_array_operator_index");
        packed_i32_cidx = (GDExtensionInterfacePackedInt32ArrayOperatorIndexConst)load("packed_int32_array_operator_index_const");
        packed_f64_idx = (GDExtensionInterfacePackedFloat64ArrayOperatorIndex)load("packed_float64_array_operator_index");
        packed_f64_cidx = (GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst)load("packed_float64_array_operator_index_const");
        packed_v2_idx = (GDExtensionInterfacePackedVector2ArrayOperatorIndex)load("packed_vector2_array_operator_index");
        packed_v2_cidx = (GDExtensionInterfacePackedVector2ArrayOperatorIndexConst)load("packed_vector2_array_operator_index_const");

        dict_idx = (GDExtensionInterfaceDictionaryOperatorIndex)load("dictionary_operator_index");
        dict_cidx = (GDExtensionInterfaceDictionaryOperatorIndexConst)load("dictionary_operator_index_const");

        classdb_register_class5 = (GDExtensionInterfaceClassdbRegisterExtensionClass5)load("classdb_register_extension_class5");
        classdb_register_method = (GDExtensionInterfaceClassdbRegisterExtensionClassMethod)load("classdb_register_extension_class_method");
        classdb_construct_object2 = (GDExtensionInterfaceClassdbConstructObject2)load("classdb_construct_object2");
        classdb_get_method_bind = (GDExtensionInterfaceClassdbGetMethodBind)load("classdb_get_method_bind");
        object_method_bind_ptrcall = (GDExtensionInterfaceObjectMethodBindPtrcall)load("object_method_bind_ptrcall");
        object_set_instance = (GDExtensionInterfaceObjectSetInstance)load("object_set_instance");

        if (!variant_new_copy || !variant_destroy || !string_name_new_utf8 || !classdb_register_class5) {
            return false;
        }

        ctor_dict = variant_get_ptr_constructor(GDEXTENSION_VARIANT_TYPE_DICTIONARY, 0);
        dtor_dict = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_DICTIONARY);
        ctor_i32 = variant_get_ptr_constructor(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, 0);
        dtor_i32 = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
        ctor_f64 = variant_get_ptr_constructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, 0);
        dtor_f64 = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
        ctor_v2 = variant_get_ptr_constructor(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, 0);
        dtor_v2 = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY);
        dtor_str = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_STRING);
        dtor_sn = variant_get_ptr_destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);

        RawStringName sn_size, sn_resize;
        string_name_new_utf8(&sn_size, "size");
        string_name_new_utf8(&sn_resize, "resize");
        i32_size = variant_get_ptr_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, &sn_size, HASH_PACKED_SIZE);
        i32_resize = variant_get_ptr_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, &sn_resize, HASH_PACKED_RESIZE);
        f64_size = variant_get_ptr_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, &sn_size, HASH_PACKED_SIZE);
        f64_resize = variant_get_ptr_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, &sn_resize, HASH_PACKED_RESIZE);
        v2_size = variant_get_ptr_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, &sn_size, HASH_PACKED_SIZE);
        v2_resize = variant_get_ptr_builtin_method(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, &sn_resize, HASH_PACKED_RESIZE);
        dtor_sn(&sn_size);
        dtor_sn(&sn_resize);

        var_from_bool = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_BOOL);
        var_from_int = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_INT);
        var_from_float = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_FLOAT);
        var_from_str = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_STRING);
        var_from_dict = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_DICTIONARY);
        var_from_i32 = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
        var_from_f64 = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
        var_from_v2 = get_variant_from_type(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY);

        var_to_bool = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_BOOL);
        var_to_int = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_INT);
        var_to_float = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_FLOAT);
        var_to_dict = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_DICTIONARY);
        var_to_i32 = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
        var_to_f64 = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
        var_to_v2 = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY);
        var_to_vec2 = get_variant_to_type(GDEXTENSION_VARIANT_TYPE_VECTOR2);

        RawStringName sn_obj, sn_notif;
        string_name_new_utf8(&sn_obj, "Object");
        string_name_new_utf8(&sn_notif, "notification");
        if (classdb_get_method_bind) {
            mb_obj_notification = classdb_get_method_bind(&sn_obj, &sn_notif, 4023243586LL);
        }
        dtor_sn(&sn_obj);
        dtor_sn(&sn_notif);

        return ctor_dict && dtor_dict && ctor_f64 && f64_resize && i32_resize && v2_resize;
    }
};

inline Api g_api;

struct StringName {
    RawStringName raw{};
    explicit StringName(const char *s) { g_api.string_name_new_utf8(&raw, s); }
    ~StringName() { g_api.dtor_sn(&raw); }
    StringName(const StringName &) = delete;
    StringName &operator=(const StringName &) = delete;
    GDExtensionConstStringNamePtr ptr() const { return &raw; }
    GDExtensionStringNamePtr mptr() { return &raw; }
};

struct GdString {
    RawString raw{};
    explicit GdString(const char *s = "") { g_api.string_new_utf8(&raw, s); }
    ~GdString() { g_api.dtor_str(&raw); }
    GdString(const GdString &) = delete;
    GdString &operator=(const GdString &) = delete;
    GDExtensionConstStringPtr ptr() const { return &raw; }
    GDExtensionStringPtr mptr() { return &raw; }
};

struct Variant {
    RawVariant raw{};
    Variant() { g_api.variant_new_nil(&raw); }
    explicit Variant(int64_t v) { g_api.var_from_int(&raw, &v); }
    explicit Variant(double v) { g_api.var_from_float(&raw, &v); }
    explicit Variant(bool v) { uint8_t b = v ? 1 : 0; g_api.var_from_bool(&raw, &b); }
    explicit Variant(const char *s) {
        RawString gs;
        g_api.string_new_utf8(&gs, s);
        g_api.var_from_str(&raw, &gs);
        g_api.dtor_str(&gs);
    }
    ~Variant() { g_api.variant_destroy(&raw); }
    Variant(const Variant &o) { g_api.variant_new_copy(&raw, &o.raw); }
    Variant &operator=(const Variant &o) {
        if (this != &o) {
            g_api.variant_destroy(&raw);
            g_api.variant_new_copy(&raw, &o.raw);
        }
        return *this;
    }
    GDExtensionVariantPtr ptr() { return &raw; }
    GDExtensionConstVariantPtr cptr() const { return &raw; }
};

struct PackedF64 {
    RawPackedF64 raw{};
    PackedF64() { g_api.ctor_f64(&raw, nullptr); }
    explicit PackedF64(GDExtensionConstVariantPtr v) {
        if (v && g_api.variant_get_type(v) == GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY) {
            g_api.var_to_f64(&raw, const_cast<GDExtensionVariantPtr>(v));
        } else {
            g_api.ctor_f64(&raw, nullptr);
        }
    }
    ~PackedF64() { g_api.dtor_f64(&raw); }
    PackedF64(const PackedF64 &) = delete;
    PackedF64 &operator=(const PackedF64 &) = delete;

    int64_t size() const {
        int64_t n = 0;
        g_api.f64_size(const_cast<RawPackedF64 *>(&raw), nullptr, &n, 0);
        return n;
    }
    void resize(int64_t n) {
        const void *args[1] = {&n};
        int64_t ret = 0;
        g_api.f64_resize(&raw, args, &ret, 1);
    }
    double *data() { return size() > 0 ? g_api.packed_f64_idx(&raw, 0) : nullptr; }
    const double *cdata() const { return size() > 0 ? g_api.packed_f64_cidx(&raw, 0) : nullptr; }
    void move_into_variant(GDExtensionVariantPtr dst) {
        g_api.variant_destroy(dst);
        g_api.var_from_f64(dst, &raw);
    }
};

struct PackedI32 {
    RawPackedI32 raw{};
    PackedI32() { g_api.ctor_i32(&raw, nullptr); }
    explicit PackedI32(GDExtensionConstVariantPtr v) {
        if (v && g_api.variant_get_type(v) == GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY) {
            g_api.var_to_i32(&raw, const_cast<GDExtensionVariantPtr>(v));
        } else {
            g_api.ctor_i32(&raw, nullptr);
        }
    }
    ~PackedI32() { g_api.dtor_i32(&raw); }
    PackedI32(const PackedI32 &) = delete;
    PackedI32 &operator=(const PackedI32 &) = delete;

    int64_t size() const {
        int64_t n = 0;
        g_api.i32_size(const_cast<RawPackedI32 *>(&raw), nullptr, &n, 0);
        return n;
    }
    void resize(int64_t n) {
        const void *args[1] = {&n};
        int64_t ret = 0;
        g_api.i32_resize(&raw, args, &ret, 1);
    }
    int32_t *data() { return size() > 0 ? g_api.packed_i32_idx(&raw, 0) : nullptr; }
    const int32_t *cdata() const { return size() > 0 ? g_api.packed_i32_cidx(&raw, 0) : nullptr; }
    void move_into_variant(GDExtensionVariantPtr dst) {
        g_api.variant_destroy(dst);
        g_api.var_from_i32(dst, &raw);
    }
};

struct PackedV2 {
    RawPackedV2 raw{};
    PackedV2() { g_api.ctor_v2(&raw, nullptr); }
    explicit PackedV2(GDExtensionConstVariantPtr v) {
        if (v && g_api.variant_get_type(v) == GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY) {
            g_api.var_to_v2(&raw, const_cast<GDExtensionVariantPtr>(v));
        } else {
            g_api.ctor_v2(&raw, nullptr);
        }
    }
    ~PackedV2() { g_api.dtor_v2(&raw); }
    PackedV2(const PackedV2 &) = delete;
    PackedV2 &operator=(const PackedV2 &) = delete;

    int64_t size() const {
        int64_t n = 0;
        g_api.v2_size(const_cast<RawPackedV2 *>(&raw), nullptr, &n, 0);
        return n;
    }
    void resize(int64_t n) {
        const void *args[1] = {&n};
        int64_t ret = 0;
        g_api.v2_resize(&raw, args, &ret, 1);
    }
    Vector2f *data() { return size() > 0 ? static_cast<Vector2f *>(g_api.packed_v2_idx(&raw, 0)) : nullptr; }
    const Vector2f *cdata() const { return size() > 0 ? static_cast<const Vector2f *>(g_api.packed_v2_cidx(&raw, 0)) : nullptr; }
    void move_into_variant(GDExtensionVariantPtr dst) {
        g_api.variant_destroy(dst);
        g_api.var_from_v2(dst, &raw);
    }
};

struct Dict {
    RawDict raw{};
    Dict() { g_api.ctor_dict(&raw, nullptr); }
    explicit Dict(GDExtensionConstVariantPtr v) {
        if (v && g_api.variant_get_type(v) == GDEXTENSION_VARIANT_TYPE_DICTIONARY) {
            g_api.var_to_dict(&raw, const_cast<GDExtensionVariantPtr>(v));
        } else {
            g_api.ctor_dict(&raw, nullptr);
        }
    }
    ~Dict() { g_api.dtor_dict(&raw); }
    Dict(const Dict &) = delete;
    Dict &operator=(const Dict &) = delete;

    GDExtensionConstVariantPtr get_cptr(const char *k) const {
        Variant kv(k);
        return g_api.dict_cidx(&raw, kv.cptr());
    }
    int64_t get_i64(const char *k, int64_t fallback = 0) const {
        GDExtensionConstVariantPtr v = get_cptr(k);
        if (!v) return fallback;
        auto t = g_api.variant_get_type(v);
        if (t == GDEXTENSION_VARIANT_TYPE_INT) {
            int64_t out = 0;
            g_api.var_to_int(&out, const_cast<GDExtensionVariantPtr>(v));
            return out;
        }
        if (t == GDEXTENSION_VARIANT_TYPE_FLOAT) {
            double out = 0.0;
            g_api.var_to_float(&out, const_cast<GDExtensionVariantPtr>(v));
            return static_cast<int64_t>(out);
        }
        return fallback;
    }
    double get_f64(const char *k, double fallback = 0.0) const {
        GDExtensionConstVariantPtr v = get_cptr(k);
        if (!v) return fallback;
        auto t = g_api.variant_get_type(v);
        if (t == GDEXTENSION_VARIANT_TYPE_FLOAT) {
            double out = 0.0;
            g_api.var_to_float(&out, const_cast<GDExtensionVariantPtr>(v));
            return out;
        }
        if (t == GDEXTENSION_VARIANT_TYPE_INT) {
            int64_t out = 0;
            g_api.var_to_int(&out, const_cast<GDExtensionVariantPtr>(v));
            return static_cast<double>(out);
        }
        return fallback;
    }
    void set_f64(const char *k, double val) {
        Variant kv(k), vv(val);
        GDExtensionVariantPtr slot = g_api.dict_idx(&raw, kv.cptr());
        g_api.variant_destroy(slot);
        g_api.variant_new_copy(slot, vv.cptr());
    }
    void set_i64(const char *k, int64_t val) {
        Variant kv(k), vv(val);
        GDExtensionVariantPtr slot = g_api.dict_idx(&raw, kv.cptr());
        g_api.variant_destroy(slot);
        g_api.variant_new_copy(slot, vv.cptr());
    }
    void set_packed_f64(const char *k, PackedF64 &arr) {
        Variant kv(k);
        GDExtensionVariantPtr slot = g_api.dict_idx(&raw, kv.cptr());
        arr.move_into_variant(slot);
    }
    void set_packed_i32(const char *k, PackedI32 &arr) {
        Variant kv(k);
        GDExtensionVariantPtr slot = g_api.dict_idx(&raw, kv.cptr());
        arr.move_into_variant(slot);
    }
    void set_packed_v2(const char *k, PackedV2 &arr) {
        Variant kv(k);
        GDExtensionVariantPtr slot = g_api.dict_idx(&raw, kv.cptr());
        arr.move_into_variant(slot);
    }
    void move_into_variant(GDExtensionVariantPtr dst) {
        g_api.variant_destroy(dst);
        g_api.var_from_dict(dst, &raw);
    }
};

}  // namespace msim
