#include <iostream>
#include "version.h"
#include "lib.h"

int main(void) {
    std::cout << "Version: " << version() << std::endl;
	std::cout << "Hello, World!" << std::endl;

    return EXIT_SUCCESS;
}

