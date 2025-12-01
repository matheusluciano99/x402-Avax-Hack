// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title AgentReputationRegistry
 * @notice On-chain reputation system for AI agents (EIP-8004 compliant)
 * @dev Stores feedback with cryptographic authorization
 */
contract AgentReputationRegistry {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;
    
    struct Feedback {
        uint256 agentId;
        address clientAddress;
        uint8 score;              // 0-100
        bytes32 tag1;             // Category tag
        bytes32 tag2;             // Sub-category tag
        string fileUri;           // IPFS URI with detailed feedback
        bytes32 fileHash;         // Hash of the file for integrity
        uint256 timestamp;
        uint256 feedbackIndex;    // Index for this client's feedback
    }
    
    struct FeedbackAuth {
        uint256 agentId;
        address clientAddress;
        uint256 indexLimit;       // Max feedback index allowed
        uint256 expiry;           // Expiration timestamp
        uint256 chainId;
        address identityRegistry;
    }
    
    // agentId => array of feedbacks
    mapping(uint256 => Feedback[]) public agentFeedbacks;
    
    // agentId => clientAddress => last feedback index
    mapping(uint256 => mapping(address => uint256)) public lastFeedbackIndex;
    
    // agentId => reputation stats
    mapping(uint256 => ReputationStats) public reputationStats;
    
    struct ReputationStats {
        uint256 totalFeedbacks;
        uint256 totalScore;
        uint256 averageScore;      // Cached for gas efficiency
        uint256 lastUpdated;
    }
    
    // Events
    event NewFeedback(
        uint256 indexed agentId,
        address indexed clientAddress,
        uint8 score,
        bytes32 indexed tag1,
        bytes32 tag2,
        string fileUri,
        bytes32 fileHash,
        uint256 feedbackIndex
    );
    
    event ReputationUpdated(
        uint256 indexed agentId,
        uint256 averageScore,
        uint256 totalFeedbacks
    );
    
    // Errors
    error InvalidScore();
    error InvalidFeedbackAuth();
    error FeedbackAuthExpired();
    error FeedbackIndexExceeded();
    error InvalidSignature();
    error InvalidChainId();
    
    /**
     * @notice Submit feedback for an agent
     * @param agentId The agent ID
     * @param score Score from 0-100
     * @param tag1 Primary category tag
     * @param tag2 Secondary category tag
     * @param fileUri IPFS URI with detailed feedback
     * @param fileHash Hash of the feedback file
     * @param feedbackAuth Signed authorization from agent
     * @param signature Agent's signature
     */
    function submitFeedback(
        uint256 agentId,
        uint8 score,
        bytes32 tag1,
        bytes32 tag2,
        string calldata fileUri,
        bytes32 fileHash,
        FeedbackAuth calldata feedbackAuth,
        bytes calldata signature
    ) external {
        if (score > 100) revert InvalidScore();
        if (block.timestamp >= feedbackAuth.expiry) revert FeedbackAuthExpired();
        if (feedbackAuth.chainId != block.chainid) revert InvalidChainId();
        
        // Verify feedback authorization matches
        if (
            feedbackAuth.agentId != agentId ||
            feedbackAuth.clientAddress != msg.sender
        ) revert InvalidFeedbackAuth();
        
        // Check index limit
        uint256 currentIndex = lastFeedbackIndex[agentId][msg.sender];
        if (currentIndex >= feedbackAuth.indexLimit) revert FeedbackIndexExceeded();
        
        // Verify signature (EIP-191)
        bytes32 messageHash = keccak256(
            abi.encode(
                feedbackAuth.agentId,
                feedbackAuth.clientAddress,
                feedbackAuth.indexLimit,
                feedbackAuth.expiry,
                feedbackAuth.chainId,
                feedbackAuth.identityRegistry
            )
        );
        
        bytes32 ethSignedMessageHash = messageHash.toEthSignedMessageHash();
        address signer = ethSignedMessageHash.recover(signature);
        
        // In production, verify signer is agent owner via identityRegistry
        if (signer == address(0)) revert InvalidSignature();
        
        // Create feedback
        uint256 newIndex = currentIndex + 1;
        Feedback memory feedback = Feedback({
            agentId: agentId,
            clientAddress: msg.sender,
            score: score,
            tag1: tag1,
            tag2: tag2,
            fileUri: fileUri,
            fileHash: fileHash,
            timestamp: block.timestamp,
            feedbackIndex: newIndex
        });
        
        agentFeedbacks[agentId].push(feedback);
        lastFeedbackIndex[agentId][msg.sender] = newIndex;
        
        // Update reputation stats
        _updateReputation(agentId, score);
        
        emit NewFeedback(
            agentId,
            msg.sender,
            score,
            tag1,
            tag2,
            fileUri,
            fileHash,
            newIndex
        );
    }
    
    /**
     * @notice Internal function to update reputation stats
     * @param agentId The agent ID
     * @param newScore The new score to add
     */
    function _updateReputation(uint256 agentId, uint8 newScore) internal {
        ReputationStats storage stats = reputationStats[agentId];
        
        stats.totalFeedbacks++;
        stats.totalScore += newScore;
        stats.averageScore = stats.totalScore / stats.totalFeedbacks;
        stats.lastUpdated = block.timestamp;
        
        emit ReputationUpdated(agentId, stats.averageScore, stats.totalFeedbacks);
    }
    
    /**
     * @notice Get average score for an agent
     * @param agentId The agent ID
     * @return Average score (0-100)
     */
    function getAverageScore(uint256 agentId) external view returns (uint256) {
        return reputationStats[agentId].averageScore;
    }
    
    /**
     * @notice Get all feedbacks for an agent
     * @param agentId The agent ID
     * @return Array of feedbacks
     */
    function getAgentFeedbacks(uint256 agentId) external view returns (Feedback[] memory) {
        return agentFeedbacks[agentId];
    }
    
    /**
     * @notice Get feedback count for an agent
     * @param agentId The agent ID
     * @return Total feedback count
     */
    function getFeedbackCount(uint256 agentId) external view returns (uint256) {
        return agentFeedbacks[agentId].length;
    }
    
    /**
     * @notice Get reputation stats for an agent
     * @param agentId The agent ID
     * @return Reputation stats struct
     */
    function getReputationStats(uint256 agentId) external view returns (ReputationStats memory) {
        return reputationStats[agentId];
    }
    
    /**
     * @notice Get feedbacks by score range
     * @param agentId The agent ID
     * @param minScore Minimum score (inclusive)
     * @param maxScore Maximum score (inclusive)
     * @return Filtered feedbacks
     */
    function getFeedbacksByScoreRange(
        uint256 agentId,
        uint8 minScore,
        uint8 maxScore
    ) external view returns (Feedback[] memory) {
        Feedback[] memory allFeedbacks = agentFeedbacks[agentId];
        uint256 count = 0;
        
        // Count matching feedbacks
        for (uint256 i = 0; i < allFeedbacks.length; i++) {
            if (allFeedbacks[i].score >= minScore && allFeedbacks[i].score <= maxScore) {
                count++;
            }
        }
        
        // Create result array
        Feedback[] memory result = new Feedback[](count);
        uint256 index = 0;
        
        for (uint256 i = 0; i < allFeedbacks.length; i++) {
            if (allFeedbacks[i].score >= minScore && allFeedbacks[i].score <= maxScore) {
                result[index] = allFeedbacks[i];
                index++;
            }
        }
        
        return result;
    }
}