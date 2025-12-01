// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title AgentIdentityRegistry
 * @notice ERC-721 based identity registry for AI agents (EIP-8004 compliant)
 * @dev Each agent is represented as an NFT with metadata stored on IPFS
 */
contract AgentIdentityRegistry is ERC721URIStorage, Ownable {
    uint256 private _agentIdCounter;
    
    struct AgentMetadata {
        string domain;           // Agent's domain (e.g., agent.example.com)
        address agentAddress;    // Agent's operational wallet
        uint256 registeredAt;    // Registration timestamp
        bool isActive;           // Active status
    }
    
    // Mapping from agentId to metadata
    mapping(uint256 => AgentMetadata) public agents;
    
    // Mapping from domain to agentId (prevent duplicate domains)
    mapping(string => uint256) public domainToAgentId;
    
    // Events
    event AgentRegistered(
        uint256 indexed agentId,
        address indexed owner,
        address indexed agentAddress,
        string domain,
        string metadataURI
    );
    
    event AgentDeactivated(uint256 indexed agentId);
    event AgentReactivated(uint256 indexed agentId);
    event AgentMetadataUpdated(uint256 indexed agentId, string newMetadataURI);
    
    // Errors
    error DomainAlreadyRegistered(string domain);
    error AgentNotActive(uint256 agentId);
    error NotAgentOwner(uint256 agentId);
    error InvalidDomain();
    error InvalidAddress();
    
    constructor() ERC721("AI Agent Identity", "AGENT") Ownable(msg.sender) {}
    
    /**
     * @notice Register a new AI agent
     * @param domain Agent's domain
     * @param agentAddress Agent's operational wallet address
     * @param metadataURI IPFS URI pointing to agent's metadata JSON
     * @return agentId The newly created agent ID
     */
    function registerAgent(
        string calldata domain,
        address agentAddress,
        string calldata metadataURI
    ) external returns (uint256) {
        if (bytes(domain).length == 0) revert InvalidDomain();
        if (agentAddress == address(0)) revert InvalidAddress();
        if (domainToAgentId[domain] != 0) revert DomainAlreadyRegistered(domain);

        uint256 agentId = ++_agentIdCounter;
        
        // Mint NFT to caller
        _safeMint(msg.sender, agentId);
        _setTokenURI(agentId, metadataURI);
        
        // Store metadata
        agents[agentId] = AgentMetadata({
            domain: domain,
            agentAddress: agentAddress,
            registeredAt: block.timestamp,
            isActive: true
        });
        
        domainToAgentId[domain] = agentId;
        
        emit AgentRegistered(agentId, msg.sender, agentAddress, domain, metadataURI);
        
        return agentId;
    }
    
    /**
     * @notice Update agent's metadata URI
     * @param agentId The agent ID
     * @param newMetadataURI New IPFS URI
     */
    function updateMetadataURI(uint256 agentId, string calldata newMetadataURI) external {
        if (ownerOf(agentId) != msg.sender) revert NotAgentOwner(agentId);
        
        _setTokenURI(agentId, newMetadataURI);
        emit AgentMetadataUpdated(agentId, newMetadataURI);
    }
    
    /**
     * @notice Deactivate an agent
     * @param agentId The agent ID
     */
    function deactivateAgent(uint256 agentId) external {
        if (ownerOf(agentId) != msg.sender) revert NotAgentOwner(agentId);
        
        agents[agentId].isActive = false;
        emit AgentDeactivated(agentId);
    }
    
    /**
     * @notice Reactivate an agent
     * @param agentId The agent ID
     */
    function reactivateAgent(uint256 agentId) external {
        if (ownerOf(agentId) != msg.sender) revert NotAgentOwner(agentId);
        
        agents[agentId].isActive = true;
        emit AgentReactivated(agentId);
    }
    
    /**
     * @notice Get agent metadata
     * @param agentId The agent ID
     * @return Agent metadata struct
     */
    function getAgent(uint256 agentId) external view returns (AgentMetadata memory) {
        return agents[agentId];
    }
    
    /**
     * @notice Check if agent is active
     * @param agentId The agent ID
     * @return True if active
     */
    function isAgentActive(uint256 agentId) external view returns (bool) {
        return agents[agentId].isActive;
    }
    
    /**
     * @notice Get total number of registered agents
     * @return Total count
     */
    function totalAgents() external view returns (uint256) {
        return _agentIdCounter;
    }
}