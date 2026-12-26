// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Rehearse, PSTRegistry, PSTAccount} from "../script/Rehearse.s.sol";
import {Test} from "forge-std/Test.sol";

contract DeploymentTest is Test {
    function testSepoliaDeploymentInOneCallAndRuntimePolicy() public {
        Rehearse rehearsal = new Rehearse();
        vm.chainId(1);
        vm.expectRevert(Rehearse.WrongChain.selector);
        rehearsal.run();
        vm.chainId(11155111);
        (PSTAccount implementation, PSTRegistry collection) = rehearsal.run();
        assertEq(collection.accountImplementation(), address(implementation));
        assertEq(implementation.owner(), address(0));
        assertEq(collection.totalMinted(), 0);
        assertEq(collection.treasury(), 0x293a101C65A367263141E0F354f1c6fCD190CEf3);
        assertLe(type(PSTAccount).creationCode.length, 49_152);
        assertLe(type(PSTRegistry).creationCode.length + 32, 49_152);
        inspectRuntime(address(collection).code);
        inspectRuntime(address(implementation).code);
    }

    function inspectRuntime(bytes memory code) private pure {
        assertGt(code.length, 0);
        assertLe(code.length, 24_576);
        bool reachable = true;
        for (uint256 i; i < code.length; ++i) {
            uint8 op = uint8(code[i]);
            if (op == 0x5b) reachable = true;
            if (op >= 0x60 && op <= 0x7f) {
                i += op - 0x5f;
            } else if (reachable) {
                require(op != 0xf4 && op != 0xf2 && op != 0xff, "forbidden runtime opcode");
                if (op == 0 || op == 0x56 || op == 0xf3 || op == 0xfd || op == 0xfe) reachable = false;
            }
        }
    }
}
