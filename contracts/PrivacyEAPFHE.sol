// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { FHE, euint32, ebool } from "@fhevm/solidity/lib/FHE.sol";
import { SepoliaConfig } from "@fhevm/solidity/config/ZamaConfig.sol";

contract PrivacyEAPFHE is SepoliaConfig {
    struct EncryptedUsage {
        uint256 id;
        euint32 encryptedService;   // Encrypted service type
        euint32 encryptedDetail;    // Encrypted usage details
        uint256 timestamp;
    }

    struct DecryptedUsage {
        string service;
        string detail;
        bool isRevealed;
    }

    uint256 public usageCount;
    mapping(uint256 => EncryptedUsage) public encryptedUsages;
    mapping(uint256 => DecryptedUsage) public decryptedUsages;

    mapping(string => euint32) private encryptedServiceCount;
    string[] private serviceList;

    mapping(uint256 => uint256) private requestToUsageId;

    event UsageSubmitted(uint256 indexed id, uint256 timestamp);
    event DecryptionRequested(uint256 indexed id);
    event UsageDecrypted(uint256 indexed id);

    modifier onlyUser(uint256 usageId) {
        _; // Placeholder for access control logic
    }

    /// @notice Submit a new encrypted usage record
    function submitEncryptedUsage(
        euint32 encryptedService,
        euint32 encryptedDetail
    ) public {
        usageCount += 1;
        uint256 newId = usageCount;

        encryptedUsages[newId] = EncryptedUsage({
            id: newId,
            encryptedService: encryptedService,
            encryptedDetail: encryptedDetail,
            timestamp: block.timestamp
        });

        decryptedUsages[newId] = DecryptedUsage({
            service: "",
            detail: "",
            isRevealed: false
        });

        emit UsageSubmitted(newId, block.timestamp);
    }

    /// @notice Request decryption of a usage record
    function requestUsageDecryption(uint256 usageId) public onlyUser(usageId) {
        EncryptedUsage storage usage = encryptedUsages[usageId];
        require(!decryptedUsages[usageId].isRevealed, "Already decrypted");

        bytes32 ;
        ciphertexts[0] = FHE.toBytes32(usage.encryptedService);
        ciphertexts[1] = FHE.toBytes32(usage.encryptedDetail);

        uint256 reqId = FHE.requestDecryption(ciphertexts, this.decryptUsage.selector);
        requestToUsageId[reqId] = usageId;

        emit DecryptionRequested(usageId);
    }

    /// @notice Callback for decrypted usage data
    function decryptUsage(
        uint256 requestId,
        bytes memory cleartexts,
        bytes memory proof
    ) public {
        uint256 usageId = requestToUsageId[requestId];
        require(usageId != 0, "Invalid request");

        EncryptedUsage storage eUsage = encryptedUsages[usageId];
        DecryptedUsage storage dUsage = decryptedUsages[usageId];
        require(!dUsage.isRevealed, "Already decrypted");

        FHE.checkSignatures(requestId, cleartexts, proof);

        string[] memory results = abi.decode(cleartexts, (string[]));

        dUsage.service = results[0];
        dUsage.detail = results[1];
        dUsage.isRevealed = true;

        if (FHE.isInitialized(encryptedServiceCount[dUsage.service]) == false) {
            encryptedServiceCount[dUsage.service] = FHE.asEuint32(0);
            serviceList.push(dUsage.service);
        }

        encryptedServiceCount[dUsage.service] = FHE.add(
            encryptedServiceCount[dUsage.service],
            FHE.asEuint32(1)
        );

        emit UsageDecrypted(usageId);
    }

    /// @notice Get decrypted usage details
    function getDecryptedUsage(uint256 usageId) public view returns (
        string memory service,
        string memory detail,
        bool isRevealed
    ) {
        DecryptedUsage storage u = decryptedUsages[usageId];
        return (u.service, u.detail, u.isRevealed);
    }

    /// @notice Get encrypted service usage count
    function getEncryptedServiceCount(string memory service) public view returns (euint32) {
        return encryptedServiceCount[service];
    }
}
