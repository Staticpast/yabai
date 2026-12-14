// NOTE: Many keys have the same hash, so the buckets have more than one entry.
static TABLE_HASH_FUNC(hashtable_test_hash)
{
    return *(uint32_t *) key % 5;
}

static TABLE_COMPARE_FUNC(hashtable_test_compare)
{
    return *(uint32_t *) key_a == *(uint32_t *) key_b;
}

TEST_FUNC(hashtable_keeps_its_entries_when_it_grows,
{
    static int value[100];
    struct table table;
    table_init(&table, 4, hashtable_test_hash, hashtable_test_compare);

    for (uint32_t i = 0; i < 100; ++i) table_add(&table, &i, &value[i]);
    TEST_CHECK(table.count, 100);
    TEST_CHECK(table.capacity > 100, true);

    for (uint32_t i = 0; i < 100; i += 2) table_remove(&table, &i);
    TEST_CHECK(table.count, 50);

    for (uint32_t i = 0; i < 100; ++i) {
        int *expected = i % 2 ? &value[i] : NULL;
        TEST_CHECK(table_find(&table, &i) == expected, true);
    }

    table_free(&table);
});
