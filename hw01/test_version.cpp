#include <gtest/gtest.h>
#include "lib.h"
#include "version.h"

TEST(VersionTest, AddPositiveNumbers) {
    EXPECT_EQ(version(), VERSION_PATCH);
}
